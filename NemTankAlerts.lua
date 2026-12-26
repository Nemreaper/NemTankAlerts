-- Nem: Tank Alerts
-- Event-driven Patch 12.1 tank alerts with fail-closed secret-value handling.

local ADDON_NAME, ns = ...
local L = ns.L
local UI = ns.UI
local CR = ns.ClientRead
local PS = ns.ProfileStore
local VC = ns.VoiceCoordinator

local NTA = {}
_G.NemTankAlerts = NTA
ns.NTA = NTA
NTA.UI = UI

local NTA_VERSION = "v12.1.24"
local NTA_MEDIA = "Interface\\AddOns\\NemTankAlerts\\Media\\"
local NTA_FONTS = "Interface\\AddOns\\NemTankAlerts\\Fonts\\"
local GCD_SPELL_ID = 61304
-- SpellConstantsDocumentation.lua, live build 69814.
local GLOBAL_RECOVERY_CATEGORY = 133
local MAX_SELECTED_COOLDOWN = 60

NTA.VERSION = NTA_VERSION
NTA.ADDON_NAME = ADDON_NAME
NTA.VOICE_PRIO_LOW = VC.PRIO_LOW
NTA.VOICE_PRIO_NORMAL = VC.PRIO_NORMAL
NTA.VOICE_PRIO_HIGH = VC.PRIO_HIGH
NTA.VOICE_PRIO_CRITICAL = VC.PRIO_CRITICAL

local pairs, ipairs = pairs, ipairs
local math_abs, math_floor, math_max = math.abs, math.floor, math.max
local string_format, string_lower = string.format, string.lower
local table_insert, table_sort = table.insert, table.sort
local type, tostring = type, tostring
local pcall = pcall

local Wipe = PS.Wipe

local IsSecret = CR.IsSecret
local PlainNumber = CR.PlainNumber
local PlainString = CR.PlainString
local PlainBoolean = CR.PlainBoolean
local SafeField = CR.SafeField
local SafeNow = CR.SafeNow

local voice = VC.state

-- Reusable scratch buffers and module-level helpers for combat hot paths.
local hot = {
    emptyOpts = {},
    immediateOpts = { immediate = true },
    defaultColor = { r = 1, g = 1, b = 1 },
    rawCooldown = {},
    gcdCooldown = {},
    defaultTextCache = {},
    activeTiers = {},
    flashGroup = nil,
    flashStyle = nil,
    flashEnabled = nil,
    flashMask = nil,
    flashPlaying = nil,
    evalDepth = 0,
    results = {},
    resultPool = {},
    rising = {},
    risingPool = {},
    latchUpdates = {},
    groupWinner = {},
    suppressedRising = {},
    renderActive = {},
    renderShown = {},
    earlySkipReasons = {
        cooldown = true,
        charges = true,
        power = true,
        runes = true,
        usable = true,
        ["override-slot"] = true,
    },
}

-- Deterministic simulator seam. Production never sets this provider.
function NTA:_SetClockForTests(provider)
    CR.SetClockForTests(provider)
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
    return PS.Copy(perf)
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
local fontCfg = {
    alertFallback = "Roboto Condensed Bold",
    uiFont = "Prototype",
    uiFallback = "PT Sans Narrow Bold",
    cjkLocales = { zhCN = true, zhTW = true, koKR = true },
    cyrillicLocales = { ruRU = true },
    latinExtLocales = { deDE = true, frFR = true, esES = true, esMX = true, ptBR = true, itIT = true },
    cjkCandidates = {
        zhTW = { "Fonts\\ARKai_T.ttf", "Fonts\\bKAI00M.ttf", "Fonts\\ARHei.ttf", "Fonts\\bHEI00M.ttf", "Fonts\\ARKai_C.ttf" },
        zhCN = { "Fonts\\ARHei.ttf", "Fonts\\ARKai_C.ttf", "Fonts\\bHEI00M.ttf", "Fonts\\bKAI00M.ttf" },
        koKR = { "Fonts\\2002.ttf", "Fonts\\K_Pagetext.TTF", "Fonts\\bHEI00M.ttf" },
    },
    cjkResolved = {},
    probeFS = nil,
    pathUsable = {},
    probeSerial = 0,
}

-- David explicitly restored all 32 quarantined fonts on 2026-09-05.
-- Keep their saved selections. Fritz Quadrata was not in that restoration.
local REMOVED_FONTS = { ["Fritz Quadrata"] = true }

function NTA.MigrateRemovedFont(profile)
    if type(profile) ~= "table" or not REMOVED_FONTS[profile.fontName] then return false end
    profile.fontName = PS.DEFAULT_FONT_NAME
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

local function IsUsableFontPath(path)
    if type(path) ~= "string" or path == "" then return false end
    if fontCfg.pathUsable[path] ~= nil then return fontCfg.pathUsable[path] end
    if not UIParent or not UIParent.CreateFontString
        or type(CreateFont) ~= "function" then return false end
    -- Attaching a distinct Font initializes cold faces without coupling paths.
    -- Setter return values do not establish that the requested face loaded.
    local ok, loaded = pcall(function()
        fontCfg.probeSerial = fontCfg.probeSerial + 1
        local fontProbeObject = CreateFont("NemTankAlertsFontProbe" .. fontCfg.probeSerial)
        fontCfg.probeFS = fontCfg.probeFS or UIParent:CreateFontString(nil, "ARTWORK")
        fontProbeObject:SetFont(path, 12, "")
        fontCfg.probeFS:SetFontObject(fontProbeObject)
        return fontCfg.probeFS:GetFont()
    end)
    fontCfg.pathUsable[path] = ok and type(loaded) == "string"
        and loaded:gsub("/", "\\"):lower() == path:gsub("/", "\\"):lower()
    return fontCfg.pathUsable[path]
end

local function ResolveCJKFont(locale)
    if fontCfg.cjkResolved[locale] ~= nil then return fontCfg.cjkResolved[locale] or nil end
    for _, path in ipairs(fontCfg.cjkCandidates[locale] or {}) do
        if IsUsableFontPath(path) then
            fontCfg.cjkResolved[locale] = path
            return path
        end
    end
    fontCfg.cjkResolved[locale] = false
    return nil
end

local function LocaleFontOverride()
    local locale = L and L:GetLocale() or "enUS"
    if fontCfg.cjkLocales[locale] then return ResolveCJKFont(locale) or STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF" end
    return nil
end

local function IsCyrillicLocale()
    local locale = L and L:GetLocale() or "enUS"
    return fontCfg.cyrillicLocales[locale] == true
end

local function IsLatinExtLocale()
    local locale = L and L:GetLocale() or "enUS"
    return fontCfg.latinExtLocales[locale] == true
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
    if IsCyrillicLocale() then return BUNDLED_FONTS[fontCfg.uiFallback] end
    return ResolveAvailableFontPath(fontCfg.uiFont) or BUNDLED_FONTS[fontCfg.uiFallback]
end

local function ResolveFontPath(name)
    local localePath = LocaleFontOverride()
    if localePath then return localePath end
    name = name or PS.DEFAULT_FONT_NAME
    -- A saved SharedMedia face that is not registered yet renders the default.
    -- The saved name is kept, so the face returns once its addon registers it.
    if not BUNDLED_FONTS[name] and not FetchSharedMedia("font", name) then name = PS.DEFAULT_FONT_NAME end
    if (IsCyrillicLocale() and NO_CYRILLIC_FONTS[name])
        or (IsLatinExtLocale() and NO_LATIN_EXT_FONTS[name]) then
        name = fontCfg.alertFallback
    end
    return ResolveAvailableFontPath(name)
        or BUNDLED_FONTS[fontCfg.alertFallback]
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
-- Spec registry and profile storage delegation
-- ============================================================

NTA.specs = {}
NTA.specList = {}
NTA.specIDMap = {}
NTA.trackedSpellIDs = {}

local VALID_ALERT_KINDS = { power = true, ability = true, ledger = true, override = true }

local flavorAdapter

function NTA:SetFlavorAdapter(adapter)
    if adapter ~= nil and type(adapter) ~= "table" then return false end
    flavorAdapter = adapter
    return true
end

function NTA:GetFlavorAdapter()
    return flavorAdapter
end

NTA.ClampAlertOffset = PS.ClampAlertOffset
NTA.TruncateUTF8 = PS.TruncateUTF8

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
    if alert.kind == "override" and (not PlainNumber(alert.overrideBaseSpellID) or alert.overrideBaseSpellID <= 0) then
        return false, "missing overrideBaseSpellID for " .. alert.key
    end
    if alert.overrideSpellIDs ~= nil then
        if type(alert.overrideSpellIDs) ~= "table" or #alert.overrideSpellIDs == 0 then
            return false, "invalid overrideSpellIDs for " .. alert.key
        end
        for _, ovID in ipairs(alert.overrideSpellIDs) do
            if not PlainNumber(ovID) or ovID <= 0 then
                return false, "invalid overrideSpellIDs entry for " .. alert.key
            end
        end
    end
    if alert.belowMax ~= nil then
        local bm = PlainNumber(alert.belowMax)
        if alert.kind ~= "power" or not bm or bm < 0 or bm ~= math_floor(bm) then
            return false, "invalid belowMax for " .. alert.key
        end
    end
    if alert.defaultEnabled ~= nil and type(alert.defaultEnabled) ~= "boolean" then
        return false, "invalid defaultEnabled for " .. alert.key
    end
    if alert.defaultSoundEnabled ~= nil and type(alert.defaultSoundEnabled) ~= "boolean" then
        return false, "invalid defaultSoundEnabled for " .. alert.key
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
        if not offset or offset < -PS.ALERT_OFFSET_LIMIT or offset > PS.ALERT_OFFSET_LIMIT then
            return false, "yOffset outside +/-" .. PS.ALERT_OFFSET_LIMIT .. " for " .. alert.key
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
    module._perfEvalLabel = "evaluate:" .. specKey
    self.specs[specKey] = module
    self.specIDMap[module.specID] = module
    table_insert(self.specList, module)

    for _, alert in ipairs(module.alerts) do
        if alert.kind == "override" and PlainNumber(alert.overrideBaseSpellID) then
            self.trackedSpellIDs[alert.overrideBaseSpellID] = alert
        end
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

function NTA:GetAlertConfig(module, alert)
    return PS.GetAlertConfig(self.db, module, alert)
end

function NTA:_MigrateProfileForTests(profile)
    return PS.MigrateProfile(profile, self.specList, self.MigrateRemovedFont)
end

function NTA:UnwrapProfilePayload(payload)
    return PS.UnwrapProfilePayload(payload, self.specList, self.MigrateRemovedFont)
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
    coolingSpell = {},
    ownCastReadyCharge = {},
    pullMutePending = {},
    oocLastResults = {},
    oocReadyAt = {},
    exclusiveSuppressed = {},
    overrideWindows = {},
    wakeGeneration = 0,
    scheduledWakeAt = nil,
    knownWakes = {},
    dead = nil,
    inPetBattle = false,
    contextSuppressed = nil,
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

local function DiagnosticsTraceActive()
    local nd = _G.NemDiagnostics
    if type(nd) ~= "table" or nd.active ~= true or nd.verbose ~= true then return false end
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
    return PS.Copy(state.readDiagnostics)
end

local function SafeSpellKnown(spellID, includeOverrides)
    if not C_SpellBook or type(C_SpellBook.IsSpellInSpellBook) ~= "function"
        or not Enum or not Enum.SpellBookSpellBank then return nil end
    local bank = Enum.SpellBookSpellBank.Player
    if IsSecret(bank) or bank == nil then return nil end
    local ok, known = pcall(C_SpellBook.IsSpellInSpellBook, spellID, bank, includeOverrides == true)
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
        local known = SafeSpellKnown(spellID, true)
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
    if not C_Spell then return nil end
    if type(C_Spell.GetSpellName) == "function" then
        local ok, name = pcall(C_Spell.GetSpellName, spellID)
        if not ok or IsSecret(name) then
            RequestSpellNameLoad(spellID)
            return nil
        end
        local plain = PlainString(name)
        if plain and plain ~= "" then
            pendingSpellLoads[spellID] = nil
            return plain
        end
        RequestSpellNameLoad(spellID)
        return nil
    end
    if type(C_Spell.GetSpellInfo) ~= "function" then return nil end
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

local function ReadRawCooldown(spellID, cooldownEvent, out)
    out = out or (hot.evalDepth > 1 and {} or hot.rawCooldown)
    return CR.ReadRawCooldown(spellID, cooldownEvent, out, CaptureReadRecord)
end

local function SameAsGlobalCooldown(raw)
    if not raw or not raw.total or raw.total <= 0 or raw.total > 2 then return false end
    local gcd = ReadRawCooldown(GCD_SPELL_ID, nil, hot.evalDepth > 1 and {} or hot.gcdCooldown)
    if not gcd or gcd.ready or not gcd.total then return false end
    if math_abs(raw.total - gcd.total) > 0.05 then return false end
    if raw.start and gcd.start and math_abs(raw.start - gcd.start) <= 0.05 then return true end
    return false
end

function hot.ProvenExpiryAt(id, spellID, retainGCD, externalProvenAt)
    if retainGCD == false then return nil end
    local expiry = state.provenExpiries[id]
    local stored = expiry and expiry.spellID == spellID and expiry.at or nil
    if stored and externalProvenAt then
        return math_max(stored, externalProvenAt)
    end
    return stored or externalProvenAt
end

function hot.ProvenExpiryElapsed(id, spellID, retainGCD, externalProvenAt, now)
    local at = hot.ProvenExpiryAt(id, spellID, retainGCD, externalProvenAt)
    return at ~= nil and now ~= nil and now >= at
end

-- GCD is continuity evidence only, never a new ability-ready observation,
-- except when an observed non-GCD cooldown for this exact spell either ends
-- while masked by a GCD (`isOnGCD=true`) or has an elapsed proven expiry.
function hot.RetainGCD(id, spellID, retainGCD, externalProvenAt, now, decision)
    if retainGCD ~= false and state.resolvedSpellIDs[id] == spellID and state.results[id] == true then
        return true, nil, decision
    end
    if hot.ProvenExpiryElapsed(id, spellID, retainGCD, externalProvenAt, now) then
        state.coolingSpell[id] = nil
        return true, nil, "cooldown-proven-expiry"
    end
    return nil, nil, decision
end

local function ReadAbilityCooldown(alert, spellID, cooldownEvent, retainGCD, externalProvenAt)
    local raw, decision = ReadRawCooldown(spellID, cooldownEvent, hot.evalDepth > 1 and {} or hot.rawCooldown)
    if not raw then return nil, nil, decision end
    local id = alert.storageID
    local now = SafeNow()
    if raw.gcd then
        if retainGCD ~= false and state.coolingSpell[id] == spellID then
            state.coolingSpell[id] = nil
            state.provenExpiries[id] = nil
            return true, nil, "cooldown-ended-in-gcd"
        end
        return hot.RetainGCD(id, spellID, retainGCD, externalProvenAt, now, decision)
    end
    if diagnosticRead then
        diagnosticRead.cooldownTotal, diagnosticRead.cooldownRemaining = raw.total, raw.remaining
    end
    if raw.disabled then
        state.provenExpiries[id] = nil
        state.coolingSpell[id] = nil
        return false, nil, decision
    end
    if raw.total and raw.total > MAX_SELECTED_COOLDOWN + 0.05 then
        state.provenExpiries[id] = nil
        state.coolingSpell[id] = nil
        DiagLog("safety", "%s live cooldown %.2f exceeds 60s", alert.storageID, raw.total)
        return nil, raw.wakeAt, "cooldown-over-limit"
    end

    local ready = raw.ready
    if not ready and not raw.nonGCD and raw.total and raw.total <= 2 and alert.baseCooldown > 2 then
        if SameAsGlobalCooldown(raw) then
            return hot.RetainGCD(id, spellID, retainGCD, externalProvenAt, now, "cooldown-gcd-math")
        elseif hot.ProvenExpiryElapsed(id, spellID, retainGCD, externalProvenAt, now) then
            state.coolingSpell[id] = nil
            return true, nil, "cooldown-proven-expiry"
        else
            -- A short readable duration can be GCD residue. UNKNOWN avoids a false falling
            -- edge and therefore avoids replay when the GCD ends. Keep an earlier proven
            -- non-GCD expiry wake if one is already pending.
            local wakeAt = raw.wakeAt
            local provenAt = hot.ProvenExpiryAt(id, spellID, retainGCD, externalProvenAt)
            if provenAt and now and provenAt > now and (not wakeAt or provenAt < wakeAt) then
                wakeAt = provenAt
            end
            return nil, wakeAt, "cooldown-short-unknown"
        end
    end

    if ready then
        state.provenExpiries[id] = nil
        state.coolingSpell[id] = nil
    else
        state.coolingSpell[id] = spellID
        if raw.wakeAt then
            local expiry = state.provenExpiries[id]
            if expiry then
                expiry.spellID = spellID
                expiry.at = raw.wakeAt
            else
                state.provenExpiries[id] = { spellID = spellID, at = raw.wakeAt }
            end
        else
            state.provenExpiries[id] = nil
        end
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
    local total, remaining = CR.ReadDurationValue(durationValue)
    if not total and not remaining then return nil end
    if remaining then
        local wakeAt = now + math_max(0, remaining)
        return wakeAt > now and wakeAt or nil
    end
    if not total or total <= 0 then return nil end
    local startValue, startKnown = SafeField(info, "cooldownStartTime")
    if not startKnown then return nil end
    local startTime = PlainNumber(startValue)
    if not startTime then return nil end
    local wakeAt = startTime + total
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
    -- Readable non-numbers, nil, or malformed numbers contradict the record.
    -- Only genuinely secret/unreadable counts may use the inactive-recharge fallback.
    if currentKnown and (type(currentValue) ~= "number" or not currentCharges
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
    state.coolingSpell[id] = nil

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

local function EvaluatePower(alert, cfg)
    local known = SafeSpellKnown(alert.spellID, alert.overrideSpellIDs ~= nil)
    if known == false and alert.overrideSpellIDs and C_Spell and type(C_Spell.GetOverrideSpell) == "function" then
        local ok, value = pcall(C_Spell.GetOverrideSpell, alert.spellID)
        local ovID = ok and not IsSecret(value) and PlainNumber(value) or nil
        if ovID then
            for _, allowed in ipairs(alert.overrideSpellIDs) do
                if allowed == ovID then
                    known = SafeSpellKnown(ovID, true)
                    break
                end
            end
        end
    end
    if known == nil then return nil, nil, nil end
    if not known then return false, nil, nil end
    local current, maximum = ReadPlayerPower(alert.powerType)
    if not current or not maximum then return nil, nil, alert.spellID end
    if maximum <= 0 then return false, nil, alert.spellID end
    local buffer = (type(cfg) == "table" and PlainNumber(cfg.belowMax)) or PlainNumber(alert.belowMax) or 0
    if buffer < 0 then buffer = 0 end
    local threshold = math_max(1, maximum - math_floor(buffer))
    return current >= threshold, nil, alert.spellID
end

local internal = {
    pullMuteGrace = 2.0,
    eventLabels = {},
    cooldownScopeBuf = {},
}
ns.internal = internal

function internal.IsVariantUsable(spellID)
    if not C_Spell or type(C_Spell.IsSpellUsable) ~= "function" then return nil end
    local ok, usable = pcall(C_Spell.IsSpellUsable, spellID)
    if not ok then return nil end
    return PlainBoolean(usable)
end

function internal.ModuleHasUsableAlert(module)
    if not module or type(module.alerts) ~= "table" then return false end
    for _, alert in ipairs(module.alerts) do
        if alert.usable == true then return true end
        if alert.spellVariants then
            for _, variant in ipairs(alert.spellVariants) do
                if variant.usable == true then return true end
            end
        end
    end
    return false
end

local function EvaluateAbility(alert, cooldownEvent, reason)
    local spellID, known, provenReadyAt = ResolveAlertSpellID(alert)
    if known == nil then return nil, nil, nil, "spell-unknown" end
    if not known then return false, nil, nil, "spell-absent" end
    if diagnosticRead then diagnosticRead.spellID = spellID end
    local variant = alert.variantBySpellID and alert.variantBySpellID[spellID] or nil
    if variant and variant.usable == true then
        local usable = internal.IsVariantUsable(spellID)
        if usable == nil then return nil, nil, spellID, "variant-usable-unknown" end
        if not usable then return false, nil, spellID, "variant-not-usable" end
    end
    if variant and PlainNumber(variant.overrideWindow) then
        local now = SafeNow()
        local windowEnd = state.overrideWindows[alert.storageID]
        if windowEnd == -1 then
            return false, nil, spellID, "override-window-expired"
        elseif windowEnd ~= nil then
            if not now or now >= windowEnd then
                state.overrideWindows[alert.storageID] = -1
                return false, nil, spellID, "override-window-expired"
            end
        elseif variant.usable ~= true then
            return false, nil, spellID, "override-window-expired"
        end
        local value, wakeAt, decision, retained
        if alert.usesCharges then value, wakeAt, decision, retained = ReadChargeAbility(alert, spellID, cooldownEvent, reason)
        else value, wakeAt, decision = ReadAbilityCooldown(alert, spellID, cooldownEvent, nil, provenReadyAt) end
        if value == true and windowEnd and windowEnd > 0 then
            return true, windowEnd, spellID, "override-window", retained
        end
        return value, wakeAt, spellID, decision, retained
    elseif state.overrideWindows[alert.storageID] == -1 then
        state.overrideWindows[alert.storageID] = nil
    end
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

local function EvaluateAlert(alert, cooldownEvent, reason, cfg)
    if alert.kind == "power" then return EvaluatePower(alert, cfg) end
    if alert.kind == "ledger" then return EvaluateLedger(alert) end
    if alert.kind == "override" then
        local baseKnown = SafeSpellKnown(alert.overrideBaseSpellID, true)
        if baseKnown == nil then return nil, nil, nil, "spell-unknown" end
        if not baseKnown then return false, nil, nil, "spell-absent" end
        if not C_Spell or type(C_Spell.GetOverrideSpell) ~= "function" then
            return nil, nil, nil, "override-api-missing"
        end
        local ok, value = pcall(C_Spell.GetOverrideSpell, alert.overrideBaseSpellID)
        if not ok or IsSecret(value) then return nil, nil, nil, "override-unknown" end
        local activeID = PlainNumber(value)
        if not activeID then return nil, nil, nil, "override-unknown" end
        if activeID == alert.spellID then
            return true, nil, alert.spellID, "override-active"
        end
        return false, nil, alert.spellID, "override-inactive"
    end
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

function internal.ComputeMoverSpan(module, fontSize)
    local scale = (PlainNumber(fontSize) or 25) / 25
    local maxAbsY = 55
    if module and type(module.alerts) == "table" then
        for _, alert in ipairs(module.alerts) do
            local absY = math_abs(ResolveAlertY(module, alert) * scale)
            if absY > maxAbsY then maxAbsY = absY end
        end
    end
    return math_max(160, math_floor((maxAbsY + 26) * 2 + 0.5))
end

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
        elseif b1 == 0xC6 and i < len and sbyte(s, i + 1) == 0x9B then
            out[#out + 1] = schar(0xEA, 0x9F, 0x9C)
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
    local displayID = AlertDisplaySpellID(alert, spellID)
    local name = SafeSpellName(displayID)
    local locale = L and L:GetLocale() or "enUS"
    local textTpl = alert.text
    local textLoc = (type(textTpl) == "string" and textTpl ~= "") and L[textTpl] or nil
    local labelTpl = alert.label
    local labelLoc = (type(labelTpl) == "string" and labelTpl ~= "") and L[labelTpl] or nil
    local nameKey = name ~= nil and name or false
    local cached = hot.defaultTextCache[alert]
    if cached and cached.displayID == displayID and cached.name == nameKey
        and cached.locale == locale and cached.textLoc == textLoc
        and cached.labelLoc == labelLoc then
        return cached.value
    end
    local value = Decorate(GetAlertString(module, alert, "text", displayID)
        or GetAlertLabel(module, alert, displayID))
    if not cached then
        cached = {}
        hot.defaultTextCache[alert] = cached
    end
    cached.displayID = displayID
    cached.name = nameKey
    cached.locale = locale
    cached.textLoc = textLoc
    cached.labelLoc = labelLoc
    cached.value = value
    return value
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

local function IsTTSSound(name)
    return type(name) == "string" and name:find(":", 1, true) ~= nil
end

local function SoundDisplayName(name)
    name = PlainString(name)
    if not name then return L["None"] end
    if not IsTTSSound(name) then return L[name] end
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

VC.Configure({
    getDB = function() return NTA.db end,
    getSoundPath = GetSoundPath,
    isTTSSound = IsTTSSound,
    getActivationTime = function() return state.activationTime end,
    getSuppressUntil = function() return NTA.suppressCueUntil end,
    onAudioDeadline = function() NTA:EvaluateCurrentSpec("audio-deadline") end,
    safeCall = SafeCall,
})

function NTA:GetManagedVoiceStateV1()
    return VC.GetManagedVoiceStateV1()
end

function NTA:GetVoiceSnapshot()
    return VC.GetSnapshot()
end

function NTA:_ResetVoiceForTests()
    VC.ResetForTests()
end

function NTA:PreviewSound(name)
    return VC.PreviewSound(name)
end

local function ApplyFlash(force)
    if not displayFrame or not displayFrame.breathGroup then return end
    local db = NTA.db or PS.CORE_DEFAULTS
    local group = displayFrame.breathGroup
    local style = db.flashStyle or "pulse"
    local enabled = db.flash ~= false
    local activeTiers = hot.activeTiers
    activeTiers[1], activeTiers[2], activeTiers[3], activeTiers[4] = false, false, false, false
    local anyActive = false
    for _, row in pairs(alertRows) do
        if row:IsShown() and not UI.IsFrameDissolving(row) then
            local tier = row._nemBreathTier or (row.alert and row.alert.priority) or NTA.VOICE_PRIO_NORMAL
            activeTiers[tier] = true
            anyActive = true
        end
    end
    local mask = (activeTiers[1] and 1 or 0)
        + (activeTiers[2] and 2 or 0)
        + (activeTiers[3] and 4 or 0)
        + (activeTiers[4] and 8 or 0)
    local shouldPlay = anyActive and enabled
    local configChanged = force or group ~= hot.flashGroup
        or style ~= hot.flashStyle or enabled ~= hot.flashEnabled
    local maskChanged = force or group ~= hot.flashGroup or mask ~= hot.flashMask
    local playChanged = force or group ~= hot.flashGroup or shouldPlay ~= hot.flashPlaying
    if not configChanged and not maskChanged and not playChanged then
        local needsSync = false
        if shouldPlay and type(group.tiers) == "table" then
            for tierId = 1, 4 do
                if activeTiers[tierId] then
                    local entry = group.tiers[tierId]
                    local ag = entry and entry.ag
                    if ag and ag.IsPlaying and not ag:IsPlaying() then
                        needsSync = true
                        break
                    end
                end
            end
        end
        if not needsSync then return end
        playChanged = true
    end
    if configChanged then group:Configure(style, enabled) end
    if maskChanged then group:SyncActiveTiers(activeTiers) end
    if playChanged or configChanged then
        if shouldPlay then group:Play() else group:Stop() end
    end
    hot.flashGroup = group
    hot.flashStyle = style
    hot.flashEnabled = enabled
    hot.flashMask = mask
    hot.flashPlaying = shouldPlay
end

function internal.StopRowGleam(row)
    if row and row.gleamAG and row.gleamAG.Stop then row.gleamAG:Stop() end
    if row and row.gleamTex and row.gleamTex.SetAlpha then row.gleamTex:SetAlpha(0) end
end

function internal.PlayRowGleam(row, r, g, b)
    if not (row and row.gleamTex and row.gleamAG) then return end
    if row.gleamTex.SetVertexColor then row.gleamTex:SetVertexColor(r, g, b, 1) end
    if row.gleamAG.IsPlaying and row.gleamAG:IsPlaying() and row.gleamAG.Stop then
        row.gleamAG:Stop()
    end
    if row.gleamAG.Play then row.gleamAG:Play() end
end

local function GetOrCreateRow(module, alert)
    local id = alert.storageID
    if alertRows[id] then return alertRows[id] end
    local tier = alert.priority or NTA.VOICE_PRIO_NORMAL
    local parent = (displayFrame and displayFrame.breathGroup and displayFrame.breathGroup:GetTierFrame(tier))
        or displayFrame
    local row = CreateFrame("Frame", nil, parent)
    row:SetSize(520, 34)
    row.storageID = id
    row.module = module
    row.alert = alert
    row._nemBreathTier = tier
    row.textFS = row:CreateFontString(nil, "OVERLAY")
    row.textFS:SetPoint("CENTER")
    row.textFS:SetJustifyH("CENTER")
    row.textFS:SetShadowColor(0, 0, 0, 0.88)
    row.textFS:SetShadowOffset(1, -1)
    row.textFS:SetWordWrap(false)
    -- Pure C++ 0.22s ADD entrance gleam on CRITICAL rows (zero OnUpdate, zero timers).
    if tier >= NTA.VOICE_PRIO_CRITICAL and row.CreateTexture and row.CreateAnimationGroup then
        local gleam = row:CreateTexture(nil, "OVERLAY", nil, 2)
        gleam:SetSize(260, 26)
        gleam:SetPoint("CENTER", row, "CENTER", 0, 0)
        if gleam.SetTexture then gleam:SetTexture(NTA_MEDIA .. "nem-glow") end
        if gleam.SetBlendMode then gleam:SetBlendMode("ADD") end
        gleam:SetAlpha(0)
        local ag = gleam:CreateAnimationGroup()
        if ag and ag.CreateAnimation then
            if ag.SetLooping then ag:SetLooping("NONE") end
            local a1 = ag:CreateAnimation("Alpha")
            if a1 then
                if a1.SetOrder then a1:SetOrder(1) end
                if a1.SetFromAlpha then a1:SetFromAlpha(0) end
                if a1.SetToAlpha then a1:SetToAlpha(0.55) end
                if a1.SetDuration then a1:SetDuration(0.07) end
                if a1.SetSmoothing then a1:SetSmoothing("OUT") end
            end
            local a2 = ag:CreateAnimation("Alpha")
            if a2 then
                if a2.SetOrder then a2:SetOrder(2) end
                if a2.SetFromAlpha then a2:SetFromAlpha(0.55) end
                if a2.SetToAlpha then a2:SetToAlpha(0) end
                if a2.SetDuration then a2:SetDuration(0.15) end
                if a2.SetSmoothing then a2:SetSmoothing("IN") end
            end
            row.gleamTex = gleam
            row.gleamAG = ag
        end
    end
    row:Hide()
    alertRows[id] = row
    return row
end

local function PrewarmSpecRows(module)
    if not module or not displayFrame or type(module.alerts) ~= "table" then return end
    for _, alert in ipairs(module.alerts) do
        GetOrCreateRow(module, alert)
    end
end

function NTA:CreateDisplayFrame()
    if displayFrame then return displayFrame end
    local db = self.db or PS.CORE_DEFAULTS
    local frame = CreateFrame("Frame", "NemTankAlertsFrame", UIParent,
        BackdropTemplateMixin and "BackdropTemplate" or nil)
    frame:SetSize(900, internal.ComputeMoverSpan(state.activeModule, db.fontSize))
    frame:SetFrameStrata("HIGH")
    frame:SetClampedToScreen(true)
    frame:SetMovable(true)
    frame:EnableMouse(false)
    frame.breathGroup = UI.CreateBreathingTierGroup(frame, {
        flashStyle = db.flashStyle or "pulse",
        enabled = db.flash ~= false,
        autoPlay = false,
    })
    displayFrame = frame
    self.display = frame

    local mover = UI.CreateMoverFrame(frame, {
        name = "NemTankAlertsMoverFrame",
        target = frame,
        frameParent = frame,
        title = L["Alert frame unlocked. Drag to reposition."],
        width = 900,
        height = internal.ComputeMoverSpan(state.activeModule, db.fontSize),
        minHeight = 160,
        defaultY = PS.CORE_DEFAULTS.y,
        strata = "DIALOG",
        fontPath = ResolveUIFont(),
        theme = GetClassTheme,
        snapThreshold = 3,
        onDragStop = function(point, relativeToName, relativePoint, x, y)
            if NTA.db then
                NTA.db.point = point or "CENTER"
                NTA.db.relativeTo = relativeToName or "UIParent"
                NTA.db.relativePoint = relativePoint or "CENTER"
                NTA.db.x = math_floor((x or 0) + 0.5)
                NTA.db.y = math_floor((y or 0) + 0.5)
            end
            if NTA.RefreshPreview then NTA.RefreshPreview() end
        end,
    })
    mover:Hide()
    moverFrame = mover
    self:ApplyDisplaySettings()
    return frame
end

function NTA:ApplyDisplaySettings()
    if not displayFrame then return end
    local db = self.db or PS.CORE_DEFAULTS
    displayFrame:ClearAllPoints()
    displayFrame:SetPoint(db.point or "CENTER", ResolveRelativeFrame(db), db.relativePoint or "CENTER",
        CR.Clamp(db.x, -10000, 10000, 0), CR.Clamp(db.y, -10000, 10000, 180))
    local fontPath = ResolveFontPath(db.fontName)
    local fontSize = math_floor(CR.Clamp(db.fontSize, 1, 100, 25) + 0.5)
    local outline = db.fontOutline or "OUTLINE"
    local scale = fontSize / 25
    if moverFrame then
        if moverFrame.SetDynamicHeight then
            moverFrame:SetDynamicHeight(internal.ComputeMoverSpan(state.activeModule, fontSize))
        end
        if moverFrame.SetTitle then
            moverFrame:SetTitle(L["Alert frame unlocked. Drag to reposition."])
        elseif moverFrame.text then
            moverFrame.text:SetText(L["Alert frame unlocked. Drag to reposition."])
        end
        if moverFrame.RefreshTheme then moverFrame:RefreshTheme() end
        if moverFrame.RefreshCoords then moverFrame:RefreshCoords() end
    end
    for _, row in pairs(alertRows) do
        UI.ApplyFont(row.textFS, fontPath, fontSize, outline)
        row.textFS:SetShadowColor(0, 0, 0, 0.88)
        row.textFS:SetShadowOffset(1, -1)
        row:ClearAllPoints()
        row:SetPoint("CENTER", displayFrame, "CENTER", 0, ResolveAlertY(row.module, row.alert) * scale)
        row._cachedAnchorY = nil
        row._cachedFontPath = nil
        row._cachedFontSize = nil
        row._cachedFontOutline = nil
        row._cachedText = nil
        row._cachedColorR = nil
        row._cachedColorG = nil
        row._cachedColorB = nil
    end
    ApplyFlash(true)
end

function NTA:ClearActiveAlerts()
    VC.CancelAudioWake()
    for _, row in pairs(alertRows) do
        internal.StopRowGleam(row)
        UI.DissolveFrame(row, hot.immediateOpts)
    end
    ApplyFlash(true)
    state.results = {}
    Wipe(state.chargeMaximums)
    Wipe(state.resolvedSpellIDs)
    Wipe(state.provenExpiries)
    Wipe(state.coolingSpell)
    Wipe(state.ownCastReadyCharge)
    Wipe(state.pullMutePending)
    Wipe(state.exclusiveSuppressed)
    Wipe(state.overrideWindows)
    voice.pendingPriority = 0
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

function hot.CompareAlertPriority(a, b)
    local ap, bp = a.alert.priority or 2, b.alert.priority or 2
    if ap ~= bp then return ap > bp end
    return a.order < b.order
end

function hot.ExclusiveHigher(a, b)
    local ap, bp = a.alert.priority or NTA.VOICE_PRIO_NORMAL, b.alert.priority or NTA.VOICE_PRIO_NORMAL
    if ap ~= bp then return ap > bp end
    local ar, br = a.alert.rank or 999, b.alert.rank or 999
    if ar ~= br then return ar < br end
    return a.order < b.order
end

local function RenderResults(module, results, useScratch)
    local active = useScratch and Wipe(hot.renderActive) or {}
    for _, result in ipairs(results) do
        if result.value == true then active[#active + 1] = result end
    end
    if #active > 1 then table_sort(active, hot.CompareAlertPriority) end

    local db = NTA.db or PS.CORE_DEFAULTS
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
        if winner then
            for i = #active, 2, -1 do active[i] = nil end
            active[1] = winner
            singleAlertDisplayID = winner.alert.storageID
        else
            Wipe(active)
        end
    else
        singleAlertDisplayID = nil
        CancelSuspension()
    end

    local shown = useScratch and Wipe(hot.renderShown) or {}
    for _, result in ipairs(active) do shown[result.alert.storageID] = true end
    for id, row in pairs(alertRows) do
        if not shown[id] then
            internal.StopRowGleam(row)
            if row:IsShown() and not UI.IsFrameDissolving(row) then
                UI.DissolveFrame(row, hot.emptyOpts)
            end
        end
    end

    local fontPath = ResolveFontPath(db.fontName)
    local fontSize = math_floor(CR.Clamp(db.fontSize, 1, 100, 25) + 0.5)
    local fontOutline = db.fontOutline or "OUTLINE"
    local scale = fontSize / 25
    for _, result in ipairs(active) do
        local alert = result.alert
        local cfg = NTA:GetAlertConfig(module, alert)
        local row = GetOrCreateRow(module, alert)
        local wasShown = row:IsShown()
        local wasDissolving = UI.IsFrameDissolving(row)
        local tier = alert.priority or NTA.VOICE_PRIO_NORMAL
        if displayFrame and displayFrame.breathGroup then
            displayFrame.breathGroup:AttachRow(row, tier)
        end
        local anchorY = ResolveAlertY(module, alert) * scale
        if row._cachedAnchorY ~= anchorY then
            row:ClearAllPoints()
            row:SetPoint("CENTER", displayFrame, "CENTER", 0, anchorY)
            row._cachedAnchorY = anchorY
        end
        if row._cachedFontPath ~= fontPath or row._cachedFontSize ~= fontSize or row._cachedFontOutline ~= fontOutline then
            UI.ApplyFont(row.textFS, fontPath, fontSize, fontOutline)
            row.textFS:SetShadowColor(0, 0, 0, 0.88)
            row.textFS:SetShadowOffset(1, -1)
            row._cachedFontPath = fontPath
            row._cachedFontSize = fontSize
            row._cachedFontOutline = fontOutline
        end
        local text = GetAlertText(module, alert, result.spellID)
        if row._cachedText ~= text then
            row.textFS:SetText(text)
            row._cachedText = text
        end
        local color = cfg.color or alert.defaultColor or hot.defaultColor
        local cr, cg, cb = CR.Clamp(color.r, 0, 1, 1), CR.Clamp(color.g, 0, 1, 1), CR.Clamp(color.b, 0, 1, 1)
        if row._cachedColorR ~= cr or row._cachedColorG ~= cg or row._cachedColorB ~= cb then
            row.textFS:SetTextColor(cr, cg, cb)
            row._cachedColorR = cr
            row._cachedColorG = cg
            row._cachedColorB = cb
        end
        UI.RiseFrame(row, hot.emptyOpts)
        if (not wasShown or wasDissolving) and tier >= NTA.VOICE_PRIO_CRITICAL and db.flash ~= false then
            internal.PlayRowGleam(row, cr, cg, cb)
        end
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
    VC.StopCurrent(SafeNow() or 0)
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
    for _, alert in ipairs(module.alerts) do
        state.latches[alert.storageID] = value
        state.ownCastReadyCharge[alert.storageID] = nil
        state.pullMutePending[alert.storageID] = nil
        state.overrideWindows[alert.storageID] = nil
    end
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
    local scope = hot.evalDepth > 0 and {} or internal.cooldownScopeBuf
    scope.all = spellKnown and spell == nil
    scope.spellID = spell
    scope.baseSpellID = base
    scope.category = cat
    scope.recovery = startRecovery
    scope.known = spellKnown and baseKnown and categoryKnown and recoveryKnown
    return scope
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
    if reason == "override-slot" then
        return alert.kind == "override" or alert.overrideBaseSpellID ~= nil, false
    end
    if reason == "usable" then
        if alert.usable == true then return true, false end
        if alert.variantBySpellID then
            local resolved = state.resolvedSpellIDs[alert.storageID]
            local variant = resolved and alert.variantBySpellID[resolved]
            if variant and variant.usable == true then return true, false end
        end
        return false, false
    end
    if reason == "power" or reason == "runes" then
        if alert.kind == "power" then return true, false end
        if reason == "power" and alert.variantBySpellID then
            local resolved = state.resolvedSpellIDs[alert.storageID]
            local variant = resolved and alert.variantBySpellID[resolved]
            if variant and variant.usable == true then return true, false end
        end
        return false, false
    end
    if reason == "charges" then return alert.usesCharges == true or alert.kind == "override", false end
    if reason == "own-cast" then return EventMatchesAlert(alert, context) or alert.kind == "override", false end
    if reason == "scoped-spell" then return EventMatchesAlert(alert, context), false end
    if reason == "known-expiry" then
        local wakeAt = state.knownWakes[alert.storageID]
        return wakeAt ~= nil and now ~= nil and wakeAt <= now, false
    end
    if reason == "cooldown" then
        if alert.kind == "override" then return true, false end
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

local function IsContextSuppressed(checkMountTaxi)
    if CR.SafeBooleanCall(_G.UnitHasVehicleUI, "player") == true then return true end
    local actionBar = _G.C_ActionBar
    local overrideFn = (type(actionBar) == "table" and type(actionBar.HasOverrideActionBar) == "function")
        and actionBar.HasOverrideActionBar or rawget(_G, "HasOverrideActionBar")
    if CR.SafeBooleanCall(overrideFn) == true then return true end
    if state.inPetBattle == true then return true end
    local petBattles = rawget(_G, "C_PetBattles")
    if type(petBattles) == "table" and CR.SafeBooleanCall(petBattles.IsInBattle) == true then return true end
    if NTA.db and NTA.db.disableInTown == true and CR.SafeBooleanCall(_G.IsResting) == true then return true end
    if checkMountTaxi and state.inCombat ~= true then
        if CR.SafeBooleanCall(_G.IsMounted) == true then return true end
        if CR.SafeBooleanCall(_G.UnitOnTaxi, "player") == true then return true end
    end
    return false
end

local function EvaluateCurrentSpec(self, reason, context, useScratch)
    local started = PerfStart()
    local module = state.activeModule
    diagnosticRead = nil
    local tracing = DiagnosticsTraceActive()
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
    local now = SafeNow()
    local resumingFromContext = false
    if hot.earlySkipReasons[reason] and state.contextSuppressed == false
        and not hiddenOutOfCombat and state.inCombat == true then
        -- Context suppression is cached by subscribed context/lifecycle events;
        -- combat hot-path events skip redundant protected context checks.
        local anyWork = false
        for _, alert in ipairs(module.alerts) do
            local id = alert.storageID
            local cfg = self:GetAlertConfig(module, alert)
            if cfg.enabled == false then
                if state.results[id] ~= false then anyWork = true; break end
            else
                if SelectAlertObservation(alert, reason, context, now) then anyWork = true; break end
                local wakeAt = state.knownWakes[id]
                if wakeAt and now and wakeAt <= now then anyWork = true; break end
            end
        end
        if not anyWork then
            PerfStop("evaluate:noop", started)
            return
        end
    else
        if IsContextSuppressed(not hiddenOutOfCombat) then
            state.contextSuppressed = true
            VC.StopCurrent(now or 0)
            self:ClearActiveAlerts()
            CancelWake()
            PerfStop("evaluate:suppressed", started)
            return
        end
        resumingFromContext = state.contextSuppressed == true
        state.contextSuppressed = false
        if hot.earlySkipReasons[reason] and not resumingFromContext
            and not hiddenOutOfCombat and state.inCombat == true then
            local anyWork = false
            for _, alert in ipairs(module.alerts) do
                local id = alert.storageID
                local cfg = self:GetAlertConfig(module, alert)
                if cfg.enabled == false then
                    if state.results[id] ~= false then anyWork = true; break end
                else
                    if SelectAlertObservation(alert, reason, context, now) then anyWork = true; break end
                    local wakeAt = state.knownWakes[id]
                    if wakeAt and now and wakeAt <= now then anyWork = true; break end
                end
            end
            if not anyWork then
                PerfStop("evaluate:noop", started)
                return
            end
        end
    end

    local results = useScratch and Wipe(hot.results) or {}
    local rising = useScratch and Wipe(hot.rising) or {}
    local resultPool = useScratch and hot.resultPool or nil
    local risingPool = useScratch and hot.risingPool or nil
    local earliestWake
    -- Commit episode edges only after evaluation and rendering succeed. A partial
    -- exception is not evidence of a false edge for already announced alerts.
    local latchUpdates = useScratch and Wipe(hot.latchUpdates) or {}
    local hasExclusive = false
    -- Keep event-observed deadlines through unreadable updates. Expiry callbacks
    -- may consume them, but cannot discover deadlines and rearm themselves.
    for order, alert in ipairs(module.alerts) do
        if alert.exclusiveGroup then hasExclusive = true end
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
            state.coolingSpell[id] = nil
            if alert.kind == "ledger" then state.ledger[alert.spellID] = nil end
        elseif observe then
            value, wakeAt, spellID, decision, retained = EvaluateAlert(alert, cooldownEvent, reason, cfg)
        end
        diagnosticRead = nil
        if observe and not retained then
            FinishReadDiagnostic(alert, trace, value, spellID, decision, now, wakeAt)
        end
        local previousSpellID = state.resolvedSpellIDs[id]
        if cfg.enabled == false or (value == false and not spellID)
            or (spellID and previousSpellID and spellID ~= previousSpellID) then
            state.provenExpiries[id] = nil
            if state.coolingSpell[id] ~= spellID then state.coolingSpell[id] = nil end
        end
        if cfg.enabled == false or (value == true and decision ~= "override-window") or (value == false and not spellID)
            or (spellID and previousSpellID and spellID ~= previousSpellID) then
            state.knownWakes[id] = nil
        end
        if observe and reason ~= "known-expiry" and (value ~= true or decision == "override-window")
            and wakeAt and now and wakeAt > now then
            state.knownWakes[id] = wakeAt
        end
        if spellID then state.resolvedSpellIDs[alert.storageID] = spellID
        elseif value == false then state.resolvedSpellIDs[alert.storageID] = nil end

        local previous = state.latches[alert.storageID]
        if spellID and previousSpellID and spellID ~= previousSpellID and alert.variantBySpellID then
            -- Variant swap (e.g., Divine Toll -> Hammer of Light or Exploding Keg -> Empty the Cellar)
            -- begins a fresh episode so the follow-up window can voice on its rising edge.
            previous = false
            latchUpdates[id] = false
        end
        if state.ownCastReadyCharge[id] and alert.usesCharges and alert.chargeMode == "ready" then
            if value == nil then
                latchUpdates[id] = false
                state.ownCastReadyCharge[id] = nil
            elseif decision == "charge-count" or value == false then
                -- Readable >= 1 remaining charge keeps its latch (no immediate replay).
                state.ownCastReadyCharge[id] = nil
            end
        end
        if value == false then
            state.pullMutePending[id] = nil
        end
        if value ~= nil then
            if reason == "test-stop" or resumingFromContext then
                latchUpdates[alert.storageID] = value
            elseif value and previous ~= true and not hiddenOutOfCombat
                and state.inCombat == true and self.db.muteReadyOnPull ~= false
                and state.pullMutePending[id] then
                state.pullMutePending[id] = nil
                local withinGrace = (not now) or (voice.combatStart <= 0)
                    or ((now - voice.combatStart) <= internal.pullMuteGrace)
                if withinGrace then
                    latchUpdates[alert.storageID] = true
                elseif cfg.soundEnabled ~= false then
                    local rIdx = #rising + 1
                    local cand = risingPool and risingPool[rIdx]
                    if not cand then
                        cand = {}
                        if risingPool then risingPool[rIdx] = cand end
                    end
                    cand.alert, cand.cfg, cand.order, cand.spellID = alert, cfg, order, spellID
                    rising[rIdx] = cand
                else
                    latchUpdates[alert.storageID] = true
                end
            elseif value and previous ~= true and cfg.soundEnabled ~= false then
                local rIdx = #rising + 1
                local cand = risingPool and risingPool[rIdx]
                if not cand then
                    cand = {}
                    if risingPool then risingPool[rIdx] = cand end
                end
                cand.alert, cand.cfg, cand.order, cand.spellID = alert, cfg, order, spellID
                rising[rIdx] = cand
            else
                latchUpdates[alert.storageID] = value
            end
        end
        local resEntry = resultPool and resultPool[order]
        if not resEntry then
            resEntry = {}
            if resultPool then resultPool[order] = resEntry end
        end
        resEntry.alert, resEntry.value, resEntry.order, resEntry.spellID = alert, value, order, spellID
        results[order] = resEntry
        state.results[alert.storageID] = value
    end

    -- Post-evaluation exclusiveGroup filter (E15): only the highest-priority ready peer
    -- in each group remains active, even on scoped cooldown or known-expiry wakes.
    if hasExclusive then
        local groupWinner = useScratch and Wipe(hot.groupWinner) or {}
        for _, entry in ipairs(results) do
            local grp = entry.alert.exclusiveGroup
            if grp and entry.value == true then
                local cur = groupWinner[grp]
                if not cur or hot.ExclusiveHigher(entry, cur) then
                    groupWinner[grp] = entry
                end
            end
        end
        for _, entry in ipairs(results) do
            local grp = entry.alert.exclusiveGroup
            local id = entry.alert.storageID
            if grp and state.exclusiveSuppressed[id] and not groupWinner[grp] then
                local cfg = self:GetAlertConfig(module, entry.alert)
                if cfg.enabled ~= false then
                    local v, wakeAt, sid = EvaluateAlert(entry.alert, false, reason, cfg)
                    entry.value = v
                    if sid then entry.spellID = sid; state.resolvedSpellIDs[id] = sid end
                    if wakeAt and now and wakeAt > now and v ~= true then state.knownWakes[id] = wakeAt end
                    state.results[id] = v
                    if v == true then
                        local cur = groupWinner[grp]
                        if not cur or hot.ExclusiveHigher(entry, cur) then groupWinner[grp] = entry end
                        if state.latches[id] ~= true and cfg.soundEnabled ~= false
                            and reason ~= "test-stop" and not resumingFromContext then
                            local rIdx = #rising + 1
                            local cand = risingPool and risingPool[rIdx]
                            if not cand then
                                cand = {}
                                if risingPool then risingPool[rIdx] = cand end
                            end
                            cand.alert, cand.cfg, cand.order, cand.spellID = entry.alert, cfg, entry.order, entry.spellID
                            rising[rIdx] = cand
                        else
                            latchUpdates[id] = true
                        end
                    elseif v ~= nil then
                        latchUpdates[id] = v
                    end
                end
            end
        end
        local suppressedRising = useScratch and Wipe(hot.suppressedRising) or {}
        for _, entry in ipairs(results) do
            local grp = entry.alert.exclusiveGroup
            if grp then
                local id = entry.alert.storageID
                if entry.value == true and groupWinner[grp] and groupWinner[grp] ~= entry then
                    entry.value = false
                    state.results[id] = false
                    latchUpdates[id] = false
                    state.exclusiveSuppressed[id] = true
                    suppressedRising[id] = true
                    if flavorAdapter and type(flavorAdapter.OnExclusiveSuppressed) == "function" then
                        SafeCall("flavor:exclusive-suppressed", flavorAdapter.OnExclusiveSuppressed, entry.alert)
                    end
                else
                    state.exclusiveSuppressed[id] = nil
                end
            end
        end
        if next(suppressedRising) ~= nil then
            local writeIdx = 0
            local totalRising = #rising
            for readIdx = 1, totalRising do
                local candidate = rising[readIdx]
                if not suppressedRising[candidate.alert.storageID] then
                    writeIdx = writeIdx + 1
                    rising[writeIdx] = candidate
                end
            end
            for clearIdx = writeIdx + 1, totalRising do rising[clearIdx] = nil end
        end
    end

    if hiddenOutOfCombat then
        for id, latchVal in pairs(latchUpdates) do state.latches[id] = latchVal end
        -- Preserve definite OOC cooldown observations across ClearActiveAlerts()
        -- so E1 muteReadyOnPull never mis-arms on spells already proven on CD OOC.
        for _, res in ipairs(results) do
            if res.value ~= nil then
                local id = res.alert.storageID
                state.oocLastResults[id] = res.value
                state.oocReadyAt[id] = state.knownWakes[id]
            end
        end
        -- Real source events can establish a falling edge between pulls. They
        -- never grant OOC presentation, speech, or a gameplay discovery timer.
        VC.StopCurrent(SafeNow() or 0)
        self:ClearActiveAlerts()
        CancelWake()
        PerfStop("evaluate:ooc", started)
        return
    end
    local winner, winnerRank = RenderResults(module, results, useScratch)
    for id, latchVal in pairs(latchUpdates) do state.latches[id] = latchVal end
    local single = self.db.singleAlertMode and not self.testMode
    if #rising > 1 then table_sort(rising, hot.CompareAlertPriority) end
    local audioDeadline
    local highestPending = 0
    for _, candidate in ipairs(rising) do
        if not single or (winner and candidate.alert.storageID == winner.alert.storageID) then
            local prio = PlainNumber(candidate.alert.priority) or NTA.VOICE_PRIO_NORMAL
            if prio > highestPending then highestPending = prio end
        end
    end
    voice.pendingPriority = highestPending
    local remainingPending = 0
    for _, candidate in ipairs(rising) do
        if not single or (winner and candidate.alert.storageID == winner.alert.storageID) then
            local selected = AlertPlaybackSound(candidate.alert, candidate.cfg.soundName, candidate.spellID)
            local played, deadline, suppressed = VC.TryPlaySound(selected, candidate.alert.priority, false,
                single and winnerRank or nil, candidate.alert.storageID)
            if played then
                state.latches[candidate.alert.storageID] = true
            elseif deadline then
                local prio = PlainNumber(candidate.alert.priority) or NTA.VOICE_PRIO_NORMAL
                if prio > remainingPending then remainingPending = prio end
                if not audioDeadline or deadline < audioDeadline then
                    audioDeadline = deadline
                end
            elseif suppressed then
                -- Permanently suppressed (voice off, solo-world mute, or "None"):
                -- commit the latch so unmuting or joining a group mid-combat does not burst.
                -- An actual PlaySoundFile start failure returns suppressed=nil so the
                -- current episode stays retryable on the next evaluation without polling.
                state.latches[candidate.alert.storageID] = true
            end
        end
    end
    voice.pendingPriority = audioDeadline and remainingPending or 0
    VC.ScheduleAudioWake(audioDeadline)
    -- Presentation/audio deadlines cannot consume gameplay expiry authority.
    if reason == "presentation-expiry" or reason == "audio-deadline" then
        if started then PerfStop(module._perfEvalLabel or ("evaluate:" .. module.specKey), started) end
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
    if started then PerfStop(module._perfEvalLabel or ("evaluate:" .. module.specKey), started) end
    if tracing and diag and type(diag.Debug) == "function" then
        pcall(diag.Debug, diag, "eval", "%s reason=%s wake=%s", module.specKey, tostring(reason), tostring(earliestWake))
    end
end

function NTA:EvaluateCurrentSpec(reason, context)
    local incumbent, deadline = singleAlertDisplayID, suspendedUntil
    local adapter = flavorAdapter
    if adapter and type(adapter.OnBeforeEvaluate) == "function" then
        SafeCall("flavor:before-eval", adapter.OnBeforeEvaluate, reason, context)
    end
    hot.evalDepth = hot.evalDepth + 1
    local ok = SafeCall("evaluate", EvaluateCurrentSpec, self, reason, context, hot.evalDepth == 1)
    hot.evalDepth = hot.evalDepth - 1
    if adapter and type(adapter.OnAfterEvaluate) == "function" then
        SafeCall("flavor:after-eval", adapter.OnAfterEvaluate, reason, context)
    end
    if not ok then
        -- An exception is UNKNOWN, not permission to leave stale advice visible.
        -- Retain successful-announcement latches but retire actionable evidence.
        diagnosticRead = nil
        VC.CancelAudioWake()
        for _, row in pairs(alertRows) do
            internal.StopRowGleam(row)
            UI.DissolveFrame(row, hot.immediateOpts)
        end
        ApplyFlash(true)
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
    return PS.Copy(state.results)
end

function NTA:GetSchedulerSnapshot(spellID)
    local ledger = PlainNumber(spellID) and state.ledger[spellID] or nil
    return {
        now = SafeNow(),
        generation = state.wakeGeneration,
        scheduledWakeAt = state.scheduledWakeAt,
        ledger = ledger and PS.Copy(ledger) or nil,
    }
end

-- Casts prompt a fresh observation. Only duration-based alerts own a cast ledger.
-- A cast never overrides readable charge refunds or cooldown resets.
local function RecordOwnCast(spellID)
    local alert = NTA.trackedSpellIDs[spellID]
    local module = state.activeModule
    if not alert or not module or alert.specKey ~= module.specKey then return false end
    if alert.kind ~= "ledger" then
        if alert.kind == "override" then return true end
        if alert.kind ~= "ability" then return false end
        -- A known consuming cast also ends prior ready/GCD continuity. The
        -- following event read may still prove a real refund/reset immediately.
        state.results[alert.storageID], state.knownWakes[alert.storageID], state.provenExpiries[alert.storageID], state.coolingSpell[alert.storageID] = nil, nil, nil, nil
        state.pullMutePending[alert.storageID] = nil
        state.oocLastResults[alert.storageID] = nil
        state.oocReadyAt[alert.storageID] = nil
        if alert.usesCharges and alert.chargeMode == "ready" then
            state.ownCastReadyCharge[alert.storageID] = true
        end
        if alert.variantBySpellID then
            local castVariant = alert.variantBySpellID[spellID]
            if castVariant and PlainNumber(castVariant.overrideWindow) then
                state.overrideWindows[alert.storageID] = -1
            else
                local now = SafeNow()
                if now then
                    for _, variant in ipairs(alert.spellVariants or {}) do
                        local win = PlainNumber(variant.overrideWindow)
                        if win and win > 0 then
                            state.overrideWindows[alert.storageID] = now + win
                            break
                        end
                    end
                end
            end
        end
        return true
    end
    if not NTA.db.enabled or state.dead ~= false then return false end
    if NTA:GetAlertConfig(module, alert).enabled == false then
        state.ledger[spellID] = nil
        return false
    end
    local now = SafeNow()
    if not now then return false end
    local predictedEnd = now + alert.predictionDuration
    local entry = state.ledger[spellID]
    if entry then
        entry.castAt = now
        entry.predictedEnd = predictedEnd
    else
        state.ledger[spellID] = { castAt = now, predictedEnd = predictedEnd }
    end
    if DiagnosticsTraceActive() then
        DiagLog("ledger", "cast spell=%d predicted=%.2f", spellID, predictedEnd)
    end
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
        if module and NTA.db then PS.EnsureSpecSettings(NTA.db, module, false) end
        if old ~= module then
            state.contextSuppressed = nil
            Wipe(state.oocLastResults)
            Wipe(state.oocReadyAt)
            ResetLatches(old, false)
            ResetLatches(module, false)
            state.activationTime = SafeNow() or 0
            if module and displayFrame and state.inCombat == false then
                PrewarmSpecRows(module)
            end
            NTA:ApplyDisplaySettings()
        end
        if NTA.panel and NTA.panel.onShow and NTA.panel.root and NTA.panel.root.IsShown
            and NTA.panel.root:IsShown() and not state.inCombat then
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

function NTA:UnregisterSpec(specKey)
    if type(specKey) ~= "string" then return false end
    local module = self.specs[specKey]
    if not module then return false end
    if state.activeModule == module then
        state.activeSpecID, state.activeModule = nil, nil
        self.activeSpec, self.activeModule = nil, nil
        StopRuntimePresentation()
    end
    self.specs[specKey] = nil
    if self.specIDMap[module.specID] == module then
        self.specIDMap[module.specID] = nil
    end
    for i = #self.specList, 1, -1 do
        if self.specList[i] == module then table.remove(self.specList, i) end
    end
    for spellID, alert in pairs(self.trackedSpellIDs) do
        if alert and alert.specKey == specKey then self.trackedSpellIDs[spellID] = nil end
    end
    return true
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
    if flavorAdapter and type(flavorAdapter.ResolveActiveSpec) == "function" then
        local ok, adapterSpecID = SafeCall("flavor:resolve-spec", flavorAdapter.ResolveActiveSpec)
        local resolvedID = ok and PlainNumber(adapterSpecID) or nil
        if resolvedID then
            specReadDegraded = false
            return ActivateSpecID(resolvedID)
        end
    end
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
-- Control actions and diagnostics bridge
-- ============================================================

function NTA:RestoreDefaults()
    if not self.db then return end
    local db = self.db
    local locale = db.localeOverride
    for key, value in pairs(PS.CORE_DEFAULTS) do
        if key ~= "localeOverride" and key ~= "specs" and key ~= "alertOffsets" then
            db[key] = PS.Copy(value)
        end
    end
    db.localeOverride = locale or "auto"
    db.specs = type(db.specs) == "table" and db.specs or {}
    db.alertOffsets = type(db.alertOffsets) == "table" and db.alertOffsets or {}
    local module = state.activeModule
    if module then
        local spec = PS.EnsureSpecSettings(db, module, false)
        for _, alert in ipairs(module.alerts) do
            spec.alerts[alert.key] = PS.DefaultAlertConfig(alert)
            db.alertOffsets[alert.key] = nil
        end
    end
    Wipe(state.oocLastResults)
    Wipe(state.oocReadyAt)
    ResetLatches(module, false)
    self:ApplyDisplaySettings()
    self:ClearActiveAlerts()
    self:EvaluateCurrentSpec("restore-defaults")
    if self.panel and self.panel.onShow then self.panel.onShow() end
    Msg(L["Default settings restored."])
end

function NTA:ClearAlertTextOverrides()
    return PS.ClearAlertTextOverrides()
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
function internal.WriteDiagnosticSnapshot(log)
    local module = state.activeModule
    log:Log("snap", "readTrace=2 spec=%s id=%s degraded=%s testMode=%s enabled=%s combatOnly=%s inCombat=%s", tostring(module and module.specKey or "none"),
        tostring(state.activeSpecID or 0), tostring(NTA:IsSpecReadDegraded()), tostring(NTA.testMode == true),
        tostring(NTA.db and NTA.db.enabled), tostring(NTA.db and NTA.db.combatOnly), tostring(state.inCombat))

    local now = SafeNow() or 0
    local managed = NTA:GetManagedVoiceStateV1()
    local pullMuted = {}
    for id in pairs(state.pullMutePending) do pullMuted[#pullMuted + 1] = id end
    table_sort(pullMuted)
    local ovWins = {}
    for id, winEnd in pairs(state.overrideWindows) do
        local numEnd = PlainNumber(winEnd)
        if numEnd and numEnd > now then
            ovWins[#ovWins + 1] = string_format("%s=%.1fs", id, numEnd - now)
        end
    end
    table_sort(ovWins)
    log:Log("voice",
        "enabled=%s active=%s prio=%s pending=%s busyIn=%.2f muteOnPull=%s pullMuted=%s disableInTown=%s soloWorld=%s soloMuted=%s ctxSuppressed=%s overrideWin=%s",
        tostring(NTA.db and NTA.db.voiceEnabled ~= false),
        tostring(managed.active),
        tostring(managed.priority),
        tostring(managed.pendingPriority),
        math_max(0, (PlainNumber(managed.busyUntil) or 0) - now),
        tostring(NTA.db and NTA.db.muteReadyOnPull ~= false),
        #pullMuted > 0 and table.concat(pullMuted, ",") or "none",
        tostring(NTA.db and NTA.db.disableInTown == true),
        tostring(NTA.db and NTA.db.muteVoiceInSoloWorld == true),
        tostring(VC.IsSoloWorldMuted()),
        tostring(state.contextSuppressed == true),
        #ovWins > 0 and table.concat(ovWins, ",") or "none")

    if not module or type(module.alerts) ~= "table" then return end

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
            tostring(row and row:IsShown() and not UI.IsFrameDissolving(row) or false),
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

-- Out-of-combat loadout awareness helper (M3): returns true | false | nil (UNKNOWN).
-- Never called in combat; unknown reads stay nil so the UI hides the badge instead of guessing.
function internal.IsAlertKnownOOC(alert)
    if not alert or state.inCombat == true then return nil end
    if alert.kind == "override" then
        return SafeSpellKnown(alert.overrideBaseSpellID, true)
    end
    if alert.kind == "power" then
        local known = SafeSpellKnown(alert.spellID, alert.overrideSpellIDs ~= nil)
        if known == false and alert.overrideSpellIDs and C_Spell and type(C_Spell.GetOverrideSpell) == "function" then
            local ok, value = pcall(C_Spell.GetOverrideSpell, alert.spellID)
            local ovID = ok and not IsSecret(value) and PlainNumber(value) or nil
            if ovID then
                for _, allowed in ipairs(alert.overrideSpellIDs) do
                    if allowed == ovID then
                        known = SafeSpellKnown(ovID, true)
                        break
                    end
                end
            end
        end
        return known
    end
    local _, known = ResolveAlertSpellID(alert)
    return known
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
        VC.StopCurrent(SafeNow() or 0)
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

-- Narrow internal surface consumed by OptionsUI.lua (loaded next).
internal.NTA_VERSION = NTA_VERSION
internal.NTA_MEDIA = NTA_MEDIA
internal.state = state
internal.BUNDLED_FONTS = BUNDLED_FONTS
internal.BUNDLED_SOUNDS = BUNDLED_SOUNDS
internal.FONT_NAMES = FONT_NAMES
internal.LSM = LSM
internal.Msg = Msg
internal.RefreshFontNames = RefreshFontNames
internal.ResolveFontPath = ResolveFontPath
internal.ResolveUIFont = ResolveUIFont
internal.GetClassTheme = GetClassTheme
internal.AlertDisplaySpellID = AlertDisplaySpellID
internal.GetAlertLabel = GetAlertLabel
internal.GetAlertDefaultText = GetAlertDefaultText
internal.GetAlertText = GetAlertText
internal.AlertOwnsSound = AlertOwnsSound
internal.AlertPlaybackSound = AlertPlaybackSound
internal.IsTTSSound = IsTTSSound
internal.SoundDisplayName = SoundDisplayName
function internal.ResetSingleAlertOwner()
    singleAlertDisplayID = nil
    CancelSuspension()
end

-- ============================================================
-- Lifecycle and event routing
-- ============================================================

local function InitializeDatabase()
    PS.InitializeDatabase(NTA, DiagLog)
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

function internal.ReadCombatState()
    if type(InCombatLockdown) ~= "function" then return nil end
    local ok, value = pcall(InCombatLockdown)
    if not ok then return nil end
    return PlainBoolean(value)
end

function internal.OnCombatEnded()
    state.inCombat = false
    voice.combatStart = 0
    voice.combatStartUsed = false
    Wipe(state.pullMutePending)
    Wipe(state.ledger)
    CancelWake()
end

function NTA:OnLogin()
    if _G.NemDiagnostics and type(_G.NemDiagnostics.RegisterSource) == "function" then
        diag = _G.NemDiagnostics:RegisterSource("NemTankAlerts", NTA_VERSION, "nta")
        if type(_G.NemDiagnostics.RegisterAlertSnapshotProvider) == "function" then
            _G.NemDiagnostics:RegisterAlertSnapshotProvider("NemTankAlerts", internal.WriteDiagnosticSnapshot)
        end
    end
    if self.profileEnvelopeRepaired then DiagLog("profile", "repaired malformed profile envelope during initialization") end
    if self.charKeyUnresolved then DiagLog("profile", "character key unreadable; profile binding kept in memory") end
    state.inCombat = internal.ReadCombatState()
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
    if event == "SPELL_UPDATE_COOLDOWN" and DiagnosticsTraceActive() then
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
        local wasInCombat = state.inCombat
        local nowInCombat = internal.ReadCombatState()
        if nowInCombat ~= nil then
            if wasInCombat == true and nowInCombat == false then
                internal.OnCombatEnded()
            else
                state.inCombat = nowInCombat
            end
        end
        ReadPlayerDeathState()
        NTA:ActivateCurrentSpec()
    elseif event == "PLAYER_DEAD" then
        state.dead = true
        state.lifeRecoveryPending = false
        state.contextSuppressed = nil
        Wipe(state.oocLastResults)
        Wipe(state.oocReadyAt)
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
        local now = SafeNow()
        voice.combatStart = now or 0
        voice.combatStartUsed = false
        Wipe(state.pullMutePending)
        if NTA.db and NTA.db.muteReadyOnPull ~= false and state.activeModule then
            for _, alert in ipairs(state.activeModule.alerts) do
                local id = alert.storageID
                local oocReadyAt = state.oocReadyAt[id]
                local oocProvenOnCD = state.oocLastResults[id] == false
                    and (not oocReadyAt or not now or now < oocReadyAt)
                if not VC.IsPullMuteExempt(alert)
                    and state.results[id] ~= false and not oocProvenOnCD then
                    state.pullMutePending[id] = true
                end
            end
        end
        Wipe(state.oocLastResults)
        Wipe(state.oocReadyAt)
        EvaluateSourceEvent("combat-start")
    elseif event == "PLAYER_REGEN_ENABLED" then
        internal.OnCombatEnded()
        if specReadDegraded then NTA:ActivateCurrentSpec() end
        EvaluateSourceEvent("combat-end")
    elseif event == "UNIT_POWER_UPDATE" or event == "UNIT_MAXPOWER" then
        local unit = PlainString((...))
        if unit == "player" then EvaluateSourceEvent("power") end
    elseif event == "SPELL_UPDATE_COOLDOWN" then
        EvaluateSourceEvent("cooldown", CooldownEventScope(...))
    elseif event == "SPELL_UPDATE_CHARGES" then
        EvaluateSourceEvent("charges")
    elseif event == "ACTIONBAR_SLOT_CHANGED" then
        EvaluateSourceEvent("override-slot")
    elseif event == "SPELL_UPDATE_USABLE" then
        if state.activeModule and internal.ModuleHasUsableAlert(state.activeModule) then
            EvaluateSourceEvent("usable")
        end
    elseif event == "RUNE_POWER_UPDATE" then
        if state.activeModule and state.activeModule.class == "DEATHKNIGHT" then
            EvaluateSourceEvent("runes")
        end
    elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
        local unit, _, spellID = ...
        unit = PlainString(unit)
        spellID = PlainNumber(spellID)
        if unit == "player" and state.activeModule and DiagnosticsTraceActive() then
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
                    state.results[id], state.resolvedSpellIDs[id], state.chargeMaximums[id], state.provenExpiries[id], state.coolingSpell[id] = nil, nil, nil, nil, nil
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
        or event == "PLAYER_CONTROL_LOST" or event == "PLAYER_CONTROL_GAINED"
        or event == "PLAYER_UPDATE_RESTING" then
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
                                local text = GetAlertText(module, alert, sid)
                                row.textFS:SetText(text)
                                row._cachedText = text
                            end
                        end
                    end
                end
                if NTA.panel and NTA.panel.onShow and NTA.panel.root and NTA.panel.root.IsShown
                    and NTA.panel.root:IsShown() and not state.inCombat then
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
    "ACTIONBAR_SLOT_CHANGED", "SPELL_UPDATE_USABLE",
    "UPDATE_OVERRIDE_ACTIONBAR", "PET_BATTLE_OPENING_START", "PET_BATTLE_OVER",
    "PLAYER_MOUNT_DISPLAY_CHANGED", "PLAYER_CONTROL_LOST", "PLAYER_CONTROL_GAINED",
    "PLAYER_UPDATE_RESTING", "SPELL_DATA_LOAD_RESULT",
}) do eventFrame:RegisterEvent(event) end
for _, event in ipairs({
    "PLAYER_SPECIALIZATION_CHANGED", "UNIT_POWER_UPDATE", "UNIT_MAXPOWER", "UNIT_SPELLCAST_SUCCEEDED",
    "UNIT_ENTERED_VEHICLE", "UNIT_EXITED_VEHICLE",
}) do eventFrame:RegisterUnitEvent(event, "player") end

eventFrame:SetScript("OnEvent", function(_, event, ...)
    local started = PerfStart()
    local label = type(event) == "string" and internal.eventLabels[event] or nil
    if not label then
        label = "event:" .. tostring(event)
        if type(event) == "string" then internal.eventLabels[event] = label end
    end
    SafeCall(label, HandleEvent, event, ...)
    diagnosticRead, diagnosticEventPayload = nil, nil
    if started then PerfStop(label, started) end
end)

local PRIMARY_COMMAND = "/nta"
local COMMAND_ALIASES = { "/nemtank", "/nemtankalerts" }
local NEEDS_SUPPORT = {
    on = true, off = true, toggle = true, test = true,
    unlock = true,
}

function internal.ShowPerformance()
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

function internal.HandleDebugArgument(argument)
    local perfCommand = argument:match("^perf%s*(%S*)")
    if perfCommand ~= nil then
        perfCommand = string_lower(perfCommand ~= "" and perfCommand or "show")
        if perfCommand == "on" then perf.enabled = true; Msg("performance instrumentation enabled")
        elseif perfCommand == "off" then perf.enabled = false; Msg("performance instrumentation disabled")
        elseif perfCommand == "reset" then Wipe(perf.rows); Msg("performance counters reset")
        else internal.ShowPerformance() end
        return true
    end
    return false
end

function NTA:RunDebug()
    local module = state.activeModule
    local managed = self:GetManagedVoiceStateV1()
    Msg("version=" .. tostring(self.VERSION)
        .. "  spec=" .. tostring(module and module.specKey or "none")
        .. "  specID=" .. tostring(state.activeSpecID or 0))
    Msg("enabled=" .. tostring(self.db and self.db.enabled)
        .. "  combatOnly=" .. tostring(self.db and self.db.combatOnly)
        .. "  voiceEnabled=" .. tostring(self.db and self.db.voiceEnabled)
        .. "  singleAlertMode=" .. tostring(self.db and self.db.singleAlertMode))
    Msg("muteReadyOnPull=" .. tostring(self.db and self.db.muteReadyOnPull ~= false)
        .. "  disableInTown=" .. tostring(self.db and self.db.disableInTown == true)
        .. "  muteVoiceInSoloWorld=" .. tostring(self.db and self.db.muteVoiceInSoloWorld == true)
        .. "  soloMuted=" .. tostring(VC.IsSoloWorldMuted())
        .. "  ctxSuppressed=" .. tostring(state.contextSuppressed == true)
        .. "  voiceActive=" .. tostring(managed.active)
        .. "  pendingPrio=" .. tostring(managed.pendingPriority))
    internal.ShowPerformance()
    if diag then
        -- Keep the complete current-spec snapshot in one diagnostics page entry.
        local lines = {}
        internal.WriteDiagnosticSnapshot({ Log = function(_, category, fmt, ...)
            lines[#lines + 1] = category .. " " .. string_format(fmt, ...)
        end })
        DiagLog("snap", "%s", table.concat(lines, "\n"))
    end
    if flavorAdapter and type(flavorAdapter.DebugLines) == "function" then
        local ok, lines = pcall(flavorAdapter.DebugLines)
        if not ok or type(lines) ~= "table" then
            lines = { "flavor debug failed: " .. tostring(lines) }
        end
        for _, line in ipairs(lines) do Msg(line) end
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
                if okInfo and PlainNumber(id) == specID then
                    local accessible = CR.AccessibleString(name)
                    if accessible then return accessible end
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
        if internal.HandleDebugArgument(string_lower(argument or "")) then return end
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
