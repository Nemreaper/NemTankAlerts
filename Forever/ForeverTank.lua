local NTA = rawget(_G, "NemTankAlerts")
local projectID, camelotID = rawget(_G, "WOW_PROJECT_ID"), rawget(_G, "WOW_PROJECT_CAMELOT")
if type(NTA) ~= "table" or projectID == nil or projectID ~= camelotID then return end

local addonName, ns = ...
local Gate = NTA.ForeverGate or (type(ns) == "table" and ns.ForeverGate)
if type(Gate) ~= "table" then return end

-- WoW Forever tank modules on the retail engine. The engine reaches this layer through
-- alert.resolveSpell, which answers (spellID, true), (nil, false) or (nil, nil) from cached
-- gate, talent, form and rank state. Event-driven only; no timer of any kind.

local Forever = { classes = {}, modules = {}, selected = nil, pendingVoices = {} }
NTA.Forever = Forever
if type(ns) == "table" then ns.Forever = Forever end

local PREFIX = "NemTankAlerts Forever: "
local BEAR_POWER_TYPE = 1   -- Rage: Bear Form and Dire Bear Form
local MAX_COOLDOWN = 60
local OFFSET_LIMIT = 400

Forever.MEDIA = "Interface\\AddOns\\" .. tostring(NTA.ADDON_NAME or addonName) .. "\\Forever\\Media\\"

-- ChrSpecialization rows named after the class at 70888: the one spec Forever reports.
Forever.CLASS_SPEC_IDS = { DRUID = 1484, PALADIN = 1486, WARRIOR = 1491 }
-- Synthetic module IDs: base + 1..9, never a real spec ID, apart from NemDpsAlerts' 16001x0 range.
Forever.SYNTHETIC_BASE = { DRUID = 1600210, PALADIN = 1600240, WARRIOR = 1600290 }

local DEF_FIELDS = { class = true, className = true, modules = true }
local MODULE_FIELDS = { key = true, specID = true, name = true, mainTabs = true, alerts = true }
local ALERT_FIELDS = {
    key = true, kind = true, ranks = true, baseCooldown = true, usesCharges = true,
    label = true, spellFallback = true, text = true, textSpellFallback = true,
    sound = true, soundFile = true, foreverMedia = true, priority = true, rank = true,
    yOffset = true, defaultColor = true, requires = true, baseline = true, form = true, usable = true,
    defaultEnabled = true, defaultSoundEnabled = true, exclusiveGroup = true,
}
local FORMS = { bear = true }
-- strict: C_Spell.IsSpellUsable as is. ignorePower: usable or only short of power.
local USABLE_MODES = { strict = true, ignorePower = true }

local function IsSecret(value)
    if type(issecretvalue) ~= "function" then return true end
    local ok, result = pcall(issecretvalue, value)
    if not ok then return true end
    if result == false then return false end
    return true
end

local function ReadNumber(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, value = pcall(fn, ...)
    if not ok or IsSecret(value) or type(value) ~= "number" then return nil end
    return value
end

-- The engine also resolves alerts for display (option labels) outside an evaluation. Only an
-- evaluation may move the caches the edge checks compare against, or the last-answer record.
local evaluating = 0

local function Logger()
    local diagnostics = rawget(_G, "NemDiagnostics")
    if type(diagnostics) ~= "table" or type(diagnostics.GetLogger) ~= "function" then return nil end
    local ok, logger = pcall(diagnostics.GetLogger, diagnostics, "nta")
    if not ok or type(logger) ~= "table" or type(logger.Log) ~= "function" then return nil end
    return logger
end

local function Log(fmt, ...)
    local logger = Logger()
    if logger then pcall(logger.Log, logger, "forever", fmt, ...) end
end

local function Msg(text)
    if DEFAULT_CHAT_FRAME then
        DEFAULT_CHAT_FRAME:AddMessage("|cffcd7f32Nem: Tank Alerts:|r " .. tostring(text))
    end
end

-- Bear Form and Dire Bear Form use Rage. Cached on form events; unreadable is nil.
local bearForm, bearRead = nil, false

local function BearNow()
    local powerType = ReadNumber(rawget(_G, "UnitPowerType"), "player")
    if powerType == nil then return nil end
    return powerType == BEAR_POWER_TYPE
end

local function ReadBearForm()
    bearRead = true
    bearForm = BearNow()
    return bearForm
end

local function Bear(record)
    if bearRead then return bearForm end
    if record then return ReadBearForm() end
    return BearNow()
end

function Forever.BearForm() return Bear(false) end

local function RequirementState(req)
    if req.node then return Gate.TalentTaken(req.node, req.entry) end
    local list, any = req.allOf, false
    if req.anyOf then list, any = req.anyOf, true end
    local sawNil = false
    for _, child in ipairs(list) do
        local state = RequirementState(child)
        if any and state == true then return true end
        if not any and state == false then return false end
        if state == nil then sawNil = true end
    end
    if sawNil then return nil end
    return not any
end
Forever.RequirementState = RequirementState

function Forever.TalentState(alert)
    if alert.requires then return RequirementState(alert.requires) end
    return true
end

-- Rank lists keep the client's rank order, which is not ascending spell ID order.
-- Highest known rank, false when no rank is known, nil when unreadable. A spellbook
-- "false" counts only once the book has loaded.
local spellbookSeen = false

function Forever.KnownRank(ranks)
    local highest, unreadable = nil, false
    for _, spellID in ipairs(ranks) do
        local known = Gate.SpellKnown(spellID)
        if known == true then
            highest = spellID
        elseif known == nil then
            unreadable = true
        end
    end
    if highest then return highest end
    if unreadable or not (spellbookSeen or Gate.SpellsReady()) then return nil end
    return false
end

-- Read on rank events and on activation, so Evaluate never walks the spellbook.
local rankCache, rankRead = {}, {}
-- Independent cooldown readiness for usable-gated alerts (e.g. Warrior Revenge), so
-- a mid-GCD usable proc can prove cooldown readiness even when the spell was hidden
-- as not-usable before the GCD started.
local cdReadyAt = {}

local function Rank(alert, record)
    if rankRead[alert] then return rankCache[alert] end
    local value = Forever.KnownRank(alert.ranks)
    if record then rankRead[alert], rankCache[alert] = true, value end
    return value
end

function Forever.Rank(alert) return Rank(alert, true) end

function Forever.RefreshRanks(entry)
    local changed = false
    if not entry then return false end
    for _, alert in ipairs(entry.module.alerts) do
        local value = Forever.KnownRank(alert.ranks)
        if not rankRead[alert] or rankCache[alert] ~= value then
            changed = true
            cdReadyAt[alert] = nil
        end
        rankRead[alert], rankCache[alert] = true, value
    end
    return changed
end

-- Last usable answer per alert: true, false or "unknown". Absent until first read.
local usableCache = {}

local function IndexField(record, key)
    return record[key]
end

local function PlainField(record, key, expectedType)
    if IsSecret(record) or type(record) ~= "table" then return nil, false end
    local ok, value = pcall(IndexField, record, key)
    if not ok or IsSecret(value) then return nil, false end
    if expectedType and type(value) ~= expectedType then return nil, false end
    return value, true
end

local function SetCdReadyAt(alert, spellID, at)
    local cached = cdReadyAt[alert]
    if cached then
        cached.spellID = spellID
        cached.at = at
    else
        cdReadyAt[alert] = { spellID = spellID, at = at }
    end
end

local function SampleUsableCooldown(alert, spellID, cooldownEvent)
    if not (C_Spell and type(C_Spell.GetSpellCooldown) == "function") then return end
    local ok, info = pcall(C_Spell.GetSpellCooldown, spellID)
    if not ok or IsSecret(info) or type(info) ~= "table" then return end

    local enabled, enabledKnown = PlainField(info, "isEnabled", "boolean")
    if not enabledKnown then return end
    if not enabled then cdReadyAt[alert] = nil; return end

    local onGCD
    if cooldownEvent then
        local gcd, gcdKnown = PlainField(info, "isOnGCD", "boolean")
        if gcdKnown then onGCD = gcd end
        if onGCD == true then return end
    end

    local active, activeKnown = PlainField(info, "isActive", "boolean")
    if activeKnown and active == false then
        SetCdReadyAt(alert, spellID, 0)
        return
    end

    local duration, durKnown = PlainField(info, "duration", "number")
    if not durKnown then
        if activeKnown and active == true and onGCD == false then
            cdReadyAt[alert] = nil
        end
        return
    end
    if duration < 0 then return end
    if duration == 0 then
        SetCdReadyAt(alert, spellID, 0)
        return
    end
    if duration <= 2 and onGCD ~= false and alert.baseCooldown > 2 then
        return
    end
    local startTime, startKnown = PlainField(info, "startTime", "number")
    if not startKnown then
        cdReadyAt[alert] = nil
        return
    end
    SetCdReadyAt(alert, spellID, startTime + duration)
end

local function ClearUsableCooldowns(entry)
    if entry then
        for _, alert in ipairs(entry.usableAlerts) do cdReadyAt[alert] = nil end
    else
        for alert in pairs(cdReadyAt) do cdReadyAt[alert] = nil end
    end
end

local function RefreshUsableCooldowns(entry, cooldownEvent)
    if not entry then return end
    for _, alert in ipairs(entry.usableAlerts) do
        if Forever.TalentState(alert) ~= false then
            local spellID = Rank(alert, false)
            if type(spellID) == "number" then
                local cached = cdReadyAt[alert]
                if cached and cached.spellID ~= spellID then cdReadyAt[alert] = nil end
                SampleUsableCooldown(alert, spellID, cooldownEvent)
            else
                cdReadyAt[alert] = nil
            end
        else
            cdReadyAt[alert] = nil
        end
    end
end

local function UsableNow(alert, spellID)
    if not (C_Spell and type(C_Spell.IsSpellUsable) == "function") then return nil end
    local ok, usable, noPower = pcall(C_Spell.IsSpellUsable, spellID)
    if not ok or IsSecret(usable) or type(usable) ~= "boolean" then return nil end
    if usable or alert.usable == "strict" then return usable end
    if IsSecret(noPower) or type(noPower) ~= "boolean" then return nil end
    return noPower
end

local function ReadUsable(alert, spellID)
    local value = UsableNow(alert, spellID)
    usableCache[alert] = value == nil and "unknown" or value
    return value
end

function Forever.UsableState(alert)
    local cached = usableCache[alert]
    if cached == "unknown" then return nil end
    return cached
end

local plans = {}           -- alert table -> { entry }
local resolution = {}      -- alert table -> reason of its last answer

local function Answer(alert, record, spellID, known, reason)
    if record then resolution[alert] = reason end
    return spellID, known
end

local function Resolve(alert, record)
    local plan = plans[alert]
    if not plan or Forever.selected ~= plan.entry then return Answer(alert, record, nil, false, "not-selected") end
    local tank = Gate.IsTank()
    if tank == false then return Answer(alert, record, nil, false, "gate-closed") end
    if tank ~= true then return Answer(alert, record, nil, nil, "gate-unknown") end

    local unknown
    local talent = Forever.TalentState(alert)
    if talent == false then return Answer(alert, record, nil, false, "talent-not-taken") end
    if talent == nil then unknown = "talent-unknown" end

    if alert.form == "bear" then
        local bear = Bear(record)
        if bear == false then return Answer(alert, record, nil, false, "not-bear") end
        if bear == nil then unknown = unknown or "form-unknown" end
    end

    local spellID = Rank(alert, record)
    if spellID == false then return Answer(alert, record, nil, false, "spell-not-known") end
    if spellID == nil then return Answer(alert, record, nil, nil, unknown or "rank-unknown") end

    if alert.usable then
        local usable
        if record then usable = ReadUsable(alert, spellID) else usable = UsableNow(alert, spellID) end
        if usable == false then return Answer(alert, record, nil, false, "not-usable") end
        if usable == nil then unknown = unknown or "usable-unknown" end
    end

    if unknown then return Answer(alert, record, nil, nil, unknown) end
    local provenAt
    if record and alert.usable then
        local cached = cdReadyAt[alert]
        if cached and cached.spellID == spellID then provenAt = cached.at end
    end
    if record then resolution[alert] = "ok" end
    return spellID, true, provenAt
end

function Forever.MarkExclusiveSuppressed(alert)
    if alert then resolution[alert] = "exclusive-group" end
end

function Forever.Resolve(alert) return Resolve(alert, true) end

local function ResolveSpell(alert)
    return Resolve(alert, evaluating > 0)
end

local function Fail(path, reason)
    error(PREFIX .. path .. ": " .. reason, 0)
end

local function IsPositiveInteger(value)
    return type(value) == "number" and value > 0 and value % 1 == 0
end

local function IsArray(value)
    if type(value) ~= "table" then return false end
    local n = #value
    for key in pairs(value) do
        if type(key) ~= "number" or key < 1 or key > n or key % 1 ~= 0 then return false end
    end
    return n > 0
end

local function IsColor(value)
    if type(value) ~= "table" then return false end
    for _, channel in ipairs({ "r", "g", "b" }) do
        local v = value[channel]
        if type(v) ~= "number" or v < 0 or v > 1 then return false end
    end
    return true
end

local GENERIC_SOUNDS = {
    ["Bell"] = true, ["Bleeper"] = true, ["Drums"] = true, ["Heartbeat Single"] = true,
    ["Lamp"] = true, ["Metal Gear Spotted"] = true, ["Oh No"] = true, ["Ping"] = true,
    ["Redfox"] = true, ["Robot Blip"] = true, ["Sharp Punch"] = true, ["Shotgun"] = true,
    ["Sonar"] = true, ["Sonarr"] = true, ["Water Drop"] = true,
}

local VALID_PRIORITIES = {
    [NTA.VOICE_PRIO_LOW] = true, [NTA.VOICE_PRIO_NORMAL] = true,
    [NTA.VOICE_PRIO_HIGH] = true, [NTA.VOICE_PRIO_CRITICAL] = true,
}

-- A spellbook fallback proves a talent only when the talent grants the alert's spell,
-- so its spells must be ranks of that alert.
local function ValidateRequirement(path, req, rankSet, watch)
    if type(req) ~= "table" then Fail(path, "requires must be a table") end
    local fields = 0
    for _ in pairs(req) do fields = fields + 1 end
    if req.node ~= nil then
        if not IsPositiveInteger(req.node) then Fail(path, "requirement node must be a positive integer") end
        if not IsPositiveInteger(req.entry) then Fail(path, "requirement node " .. req.node .. " needs a positive entry") end
        local expected = 2
        if req.spells ~= nil then
            expected = 3
            if not IsArray(req.spells) then Fail(path, "requirement spells must be a non-empty list") end
            for _, spellID in ipairs(req.spells) do
                if not rankSet[spellID] then Fail(path, "fallback spell " .. tostring(spellID) .. " is not a rank of this alert") end
            end
        end
        if fields ~= expected then Fail(path, "a node requirement takes only node, entry and spells") end
        watch[#watch + 1] = req
        return
    end
    local list = req.anyOf or req.allOf
    if list == nil or fields ~= 1 then Fail(path, "requires needs exactly one of node, anyOf or allOf") end
    if not IsArray(list) then Fail(path, "anyOf / allOf must be a non-empty list") end
    for i, child in ipairs(list) do ValidateRequirement(path .. "[" .. i .. "]", child, rankSet, watch) end
end

local function ValidateAlert(path, alert, watch, keys, ranksSeen)
    if type(alert) ~= "table" then Fail(path, "alert must be a table") end
    for field in pairs(alert) do
        if not ALERT_FIELDS[field] then Fail(path, "unknown alert field " .. tostring(field)) end
    end
    local key = alert.key
    if type(key) ~= "string" or not key:match("^%l[%l%d_]*$") then Fail(path, "alert key must match %l[%l%d_]*") end
    path = path .. "/" .. key
    if keys[key] then Fail(path, "duplicate alert key") end
    keys[key] = true
    if alert.kind ~= "ability" then Fail(path, "kind must be ability") end
    if alert.usesCharges ~= false then Fail(path, "usesCharges must be false: no Forever spell has charges") end
    if type(alert.baseCooldown) ~= "number" or alert.baseCooldown <= 0 or alert.baseCooldown > MAX_COOLDOWN then
        Fail(path, "baseCooldown must be in 0 < cd <= 60")
    end
    if not IsArray(alert.ranks) then Fail(path, "ranks must be a non-empty list") end
    local rankSet = {}
    for _, spellID in ipairs(alert.ranks) do
        if not IsPositiveInteger(spellID) then Fail(path, "rank spell IDs must be positive integers") end
        if rankSet[spellID] or ranksSeen[spellID] then Fail(path, "duplicate rank spell ID " .. spellID) end
        rankSet[spellID], ranksSeen[spellID] = true, true
    end
    for _, field in ipairs({ "label", "spellFallback", "text", "textSpellFallback" }) do
        if type(alert[field]) ~= "string" or alert[field] == "" then Fail(path, field .. " is required") end
    end
    if type(alert.sound) ~= "string"
        or (not alert.sound:find(": ", 1, true) and not GENERIC_SOUNDS[alert.sound]) then
        Fail(path, "sound must be a stable voice name")
    end
    if type(alert.soundFile) ~= "string" or not alert.soundFile:match("^[%w_]+%.ogg$") then
        Fail(path, "soundFile must be a bare .ogg file name")
    end
    if alert.foreverMedia ~= nil and alert.foreverMedia ~= true then Fail(path, "foreverMedia must be true or absent") end
    if not VALID_PRIORITIES[alert.priority] then Fail(path, "priority must be an NTA.VOICE_PRIO_* value") end
    if not IsPositiveInteger(alert.rank) then Fail(path, "rank must be a positive integer") end
    if type(alert.yOffset) ~= "number" or alert.yOffset < -OFFSET_LIMIT or alert.yOffset > OFFSET_LIMIT then
        Fail(path, "yOffset must be within +/-" .. OFFSET_LIMIT)
    end
    if not IsColor(alert.defaultColor) then Fail(path, "defaultColor needs r, g, b in 0..1") end
    if (alert.requires ~= nil) == (alert.baseline == true) then
        Fail(path, "needs exactly one of requires or baseline = true")
    end
    if alert.baseline ~= nil and alert.baseline ~= true then Fail(path, "baseline must be true or absent") end
    if alert.requires ~= nil then ValidateRequirement(path, alert.requires, rankSet, watch) end
    if alert.form ~= nil and not FORMS[alert.form] then Fail(path, "unknown form " .. tostring(alert.form)) end
    if alert.usable ~= nil and not USABLE_MODES[alert.usable] then Fail(path, "unknown usable mode " .. tostring(alert.usable)) end
    if alert.defaultEnabled ~= nil and type(alert.defaultEnabled) ~= "boolean" then Fail(path, "defaultEnabled must be a boolean") end
    if alert.defaultSoundEnabled ~= nil and type(alert.defaultSoundEnabled) ~= "boolean" then Fail(path, "defaultSoundEnabled must be a boolean") end
    if alert.exclusiveGroup ~= nil and (type(alert.exclusiveGroup) ~= "string" or alert.exclusiveGroup == "") then
        Fail(path, "exclusiveGroup must be a non-empty string")
    end
end

local usedSynthetic = {}

local function ValidateDefinition(def)
    if type(def) ~= "table" then Fail("?", "class definition must be a table") end
    local class = def.class
    if type(class) ~= "string" or not Forever.CLASS_SPEC_IDS[class] or not Gate.CLASSES[class] then
        Fail(tostring(class), "unknown class")
    end
    for field in pairs(def) do
        if not DEF_FIELDS[field] then Fail(class, "unknown definition field " .. tostring(field)) end
    end
    if Forever.classes[class] then Fail(class, "class is already registered") end
    if type(def.className) ~= "string" or def.className == "" then Fail(class, "className is required") end
    if not IsArray(def.modules) then Fail(class, "modules must be a non-empty list") end

    local classInfo, base = Gate.CLASSES[class], Forever.SYNTHETIC_BASE[class]
    local keys, ids, plansOut = {}, {}, {}
    for index, mod in ipairs(def.modules) do
        local path = class .. "/module[" .. index .. "]"
        if type(mod) ~= "table" then Fail(path, "module must be a table") end
        for field in pairs(mod) do
            if not MODULE_FIELDS[field] then Fail(path, "unknown module field " .. tostring(field)) end
        end
        local key = mod.key
        if type(key) ~= "string" or not (key == "FOREVER_" .. class or key:match("^FOREVER_" .. class .. "_[A-Z0-9_]+$")) then
            Fail(path, "module key must be FOREVER_" .. class .. " or FOREVER_" .. class .. "_<TAB>")
        end
        path = class .. "/" .. key
        if key:match("_FOREVER$") then Fail(path, "module key must not end in _FOREVER") end
        if keys[key] or (NTA.specs and NTA.specs[key]) then Fail(path, "duplicate module key") end
        keys[key] = true
        local id = mod.specID
        if not IsPositiveInteger(id) or id <= base or id > base + 9 then
            Fail(path, "specID must be a synthetic ID in " .. (base + 1) .. ".." .. (base + 9))
        end
        if ids[id] or usedSynthetic[id] or (NTA.specIDMap and NTA.specIDMap[id]) then Fail(path, "duplicate specID") end
        ids[id] = true
        if type(mod.name) ~= "string" or mod.name == "" then Fail(path, "name is required") end
        if not IsArray(mod.mainTabs) then Fail(path, "mainTabs must be a non-empty list") end
        for _, tab in ipairs(mod.mainTabs) do
            if not classInfo.tank[tab] then Fail(path, "main tab " .. tostring(tab) .. " is not a " .. class .. " tank tab") end
        end
        if not IsArray(mod.alerts) then Fail(path, "alerts must be a non-empty list") end
        local watch, alertKeys, ranksSeen = {}, {}, {}
        for i, alert in ipairs(mod.alerts) do
            ValidateAlert(path .. "/alert[" .. i .. "]", alert, watch, alertKeys, ranksSeen)
            for _, spellID in ipairs(alert.ranks) do
                local owner = NTA.trackedSpellIDs and NTA.trackedSpellIDs[spellID]
                if owner ~= nil then Fail(path, "rank " .. spellID .. " is already tracked by " .. tostring(owner.storageID)) end
            end
        end
        plansOut[#plansOut + 1] = { def = mod, watch = watch }
    end
    return plansOut
end

-- Forever-only voices are registered by Forever\ForeverVoices.lua under the same stable
-- name; the declared file must be the one that file ships.
local function PrepareSound(path, alert)
    if not alert.foreverMedia then return end
    alert.soundPath = Forever.MEDIA .. alert.soundFile
    local voices = NTA.ForeverVoices
    local stem = type(voices) == "table" and type(voices.cues) == "table" and voices.cues[alert.sound] or nil
    if stem == nil then
        Forever.pendingVoices[#Forever.pendingVoices + 1] = alert.sound
    elseif stem .. ".ogg" ~= alert.soundFile then
        Fail(path, "voice " .. alert.sound .. " ships as " .. tostring(stem) .. ".ogg, not " .. alert.soundFile)
    end
end

-- An engine rejection after an earlier module registered removes that class's modules again.
local function Rollback(keys)
    for _, key in ipairs(keys) do
        local module = NTA.specs[key]
        NTA.specs[key] = nil
        for i = #NTA.specList, 1, -1 do
            if NTA.specList[i] == module then table.remove(NTA.specList, i) end
        end
        if module and NTA.specIDMap[module.specID] == module then NTA.specIDMap[module.specID] = nil end
        if module then
            for _, alert in ipairs(module.alerts) do
                for _, spellID in ipairs(alert.ranks or {}) do
                    if NTA.trackedSpellIDs[spellID] == alert then NTA.trackedSpellIDs[spellID] = nil end
                end
            end
        end
    end
end

local function CopyList(list)
    local out = {}
    for i, value in ipairs(list or {}) do out[i] = value end
    return out
end

local function SelectEntry(class)
    if class == nil or Gate.IsTank() ~= true then return nil end
    local top = Gate.TopTabs()
    local info = Forever.classes[class]
    if type(top) ~= "table" or not info then return nil end
    for _, entry in ipairs(info.modules) do
        for _, tab in ipairs(entry.mainTabs) do
            if top[tab] then return entry end
        end
    end
    return nil
end

local playerClass
local function PlayerClass()
    if playerClass == nil and type(Gate.PlayerClass) == "function" then playerClass = Gate.PlayerClass() end
    return playerClass
end

function Forever.Route()
    local entry = SelectEntry(PlayerClass())
    local changed = Forever.selected ~= entry
    Forever.selected = entry
    if changed then ClearUsableCooldowns() end
    return changed
end

local function ActiveEntry()
    local entry = Forever.selected
    if entry and NTA.db and NTA.activeModule == entry.module then return entry end
    return nil
end

local function Reevaluate(reason)
    if ActiveEntry() then NTA:EvaluateCurrentSpec(reason) end
end

function Forever.RegisterClass(def)
    local plansIn = ValidateDefinition(def)
    local class = def.class
    local info = { class = class, modules = {} }
    local registered = {}
    for _, plan in ipairs(plansIn) do
        local mod = plan.def
        local path = class .. "/" .. mod.key
        for _, alert in ipairs(mod.alerts) do
            alert.spellID = alert.ranks[1]
            PrepareSound(path .. "/" .. alert.key, alert)
            alert.resolveSpell = ResolveSpell
        end
        local module = { class = class, className = def.className, specID = mod.specID,
                         specName = mod.name, alerts = mod.alerts }
        local ok, result = pcall(NTA.RegisterSpec, NTA, mod.key, module)
        if NTA.specs[mod.key] then registered[#registered + 1] = mod.key end
        if not ok or result ~= true or NTA.specs[mod.key] ~= module then
            Rollback(registered)
            Fail(path, "engine registration failed: " .. tostring(result))
        end
        local entry = { key = mod.key, class = class, module = module, mainTabs = CopyList(mod.mainTabs),
                        hasForm = false, usableAlerts = {} }
        for _, alert in ipairs(module.alerts) do
            for _, spellID in ipairs(alert.ranks) do NTA.trackedSpellIDs[spellID] = alert end
            plans[alert] = { entry = entry }
            entry.hasForm = entry.hasForm or alert.form ~= nil
            if alert.usable then entry.usableAlerts[#entry.usableAlerts + 1] = alert end
        end
        info.modules[#info.modules + 1] = entry
    end
    for index, entry in ipairs(info.modules) do
        Forever.modules[entry.key] = entry
        usedSynthetic[entry.module.specID] = true
        for _, req in ipairs(plansIn[index].watch) do Gate.WatchTalent(class, req.node, req.entry, req.spells) end
    end
    Forever.classes[class] = info
    Forever.Route()
    return true
end

-- The engine reads the spec through C_SpecializationInfo, which cannot tell a Forever tank
-- from any other build of the class. With the gate open the selected module is activated
-- by its synthetic ID; otherwise the engine's own read finds no module and deactivates.
local coreActivateCurrentSpec = NTA.ActivateCurrentSpec
function NTA:ActivateCurrentSpec(...)
    Forever.Route()
    local entry = Forever.selected
    if entry then
        Forever.RefreshRanks(entry)
        return self:ActivateSpecID(entry.module.specID)
    end
    return coreActivateCurrentSpec(self, ...)
end

local inUsableReeval = 0
local coreEvaluateCurrentSpec = NTA.EvaluateCurrentSpec
function NTA:EvaluateCurrentSpec(reason, context, ...)
    local entry = ActiveEntry()
    if entry then
        if reason == "death" or reason == "opaque-cast" then
            ClearUsableCooldowns(entry)
        elseif reason == "own-cast" and inUsableReeval == 0 then
            if type(context) == "number" then
                for _, alert in ipairs(entry.usableAlerts) do
                    for _, rankID in ipairs(alert.ranks) do
                        if rankID == context then cdReadyAt[alert] = nil; break end
                    end
                end
            end
        elseif reason == "cooldown" then
            RefreshUsableCooldowns(entry, true)
        elseif reason == "activate" or reason == "combat-start" or reason == "combat-end"
            or reason == "life-state" or reason == "forever-gate" or reason == "forever-rank"
            or reason == "context" then
            RefreshUsableCooldowns(entry, false)
        end
    end
    evaluating = evaluating + 1
    local ok, result = pcall(coreEvaluateCurrentSpec, self, reason, context, ...)
    evaluating = evaluating - 1
    if not ok then error(result, 0) end
    return result
end

function Forever.OnGateChanged()
    local changed = Forever.Route()
    Log("gate tank=%s reason=%s module=%s", tostring(Gate.IsTank()), tostring(Gate.state and Gate.state.reason),
        tostring(Forever.selected and Forever.selected.key or "none"))
    if not NTA.db then return end
    if changed then
        NTA:ActivateCurrentSpec()
    else
        Forever.RefreshRanks(Forever.selected)
        Reevaluate("forever-gate")
    end
end

Gate.RegisterCallback(Forever.OnGateChanged)

-- The ranks of the alerts whose usable answer changed, or nil.
local function UsableChanged()
    local entry = ActiveEntry()
    if not entry then return nil end
    local changed
    for _, alert in ipairs(entry.usableAlerts) do
        if Forever.TalentState(alert) ~= false then
            local spellID = Rank(alert, true)
            if spellID then
                local before = usableCache[alert]
                ReadUsable(alert, spellID)
                if usableCache[alert] ~= before then
                    changed = changed or {}
                    changed[#changed + 1] = spellID
                end
            end
        end
    end
    return changed
end

-- Re-observes only the alerts whose usable answer changed: the engine scopes an "own-cast"
-- evaluation to the alert tracking that spell. A whole-module pass would re-read every other
-- cooldown inside the GCD, and the engine cannot prove a GCD here (spell 61304 is absent at 70888).
local function ReevaluateUsable(spellIDs)
    if not spellIDs or not ActiveEntry() then return end
    inUsableReeval = inUsableReeval + 1
    local ok, err = pcall(function()
        for _, spellID in ipairs(spellIDs) do
            Log("usable changed spell=%s", tostring(spellID))
            NTA:EvaluateCurrentSpec("own-cast", spellID)
        end
    end)
    inUsableReeval = inUsableReeval - 1
    if not ok then error(err, 0) end
end

local function FormChanged()
    local previous, wasRead = bearForm, bearRead
    ReadBearForm()
    if wasRead and previous == bearForm then return false end
    local entry = ActiveEntry()
    return entry ~= nil and entry.hasForm
end

Forever.EVENTS = {
    "UPDATE_SHAPESHIFT_FORM", "PLAYER_ENTERING_WORLD", "SPELL_UPDATE_USABLE",
    "SPELLS_CHANGED", "LEARNED_SPELL_IN_SKILL_LINE",
}

function Forever.OnEvent(_, event)
    local reason
    if event == "UNIT_DISPLAYPOWER" then
        if FormChanged() then reason = "forever-form" end
    elseif event == "UPDATE_SHAPESHIFT_FORM" then
        local form = FormChanged()
        local usable = UsableChanged()
        if form then reason = "forever-form" else ReevaluateUsable(usable) end
    elseif event == "SPELL_UPDATE_USABLE" then
        ReevaluateUsable(UsableChanged())
    elseif event == "PLAYER_ENTERING_WORLD" then
        local form = FormChanged()
        local ranks = Forever.RefreshRanks(ActiveEntry())
        if form then reason = "forever-form" elseif ranks then reason = "forever-rank" end
    elseif event == "SPELLS_CHANGED" or event == "LEARNED_SPELL_IN_SKILL_LINE" then
        if event == "SPELLS_CHANGED" then spellbookSeen = true end
        if Forever.RefreshRanks(ActiveEntry()) then reason = "forever-rank" end
    end
    if reason then Reevaluate(reason) end
end

local frame = CreateFrame("Frame")
for _, event in ipairs(Forever.EVENTS) do pcall(frame.RegisterEvent, frame, event) end
pcall(frame.RegisterUnitEvent, frame, "UNIT_DISPLAYPOWER", "player")
frame:SetScript("OnEvent", Forever.OnEvent)
Forever.frame = frame

local function TabLine(points, classInfo)
    if type(points) ~= "table" or not classInfo then return "<none>" end
    local parts = {}
    for _, tab in ipairs(classInfo.order) do
        parts[#parts + 1] = tostring(classInfo.names[tab]) .. "=" .. tostring(points[tab])
    end
    return table.concat(parts, " ")
end

local function RequirementText(req)
    if req == nil then return "baseline" end
    if req.node then
        local live, source = Gate.IsTalentTaken(req.node, req.entry, req.spells)
        return req.node .. ":" .. req.entry .. "=" .. tostring(Gate.TalentTaken(req.node, req.entry))
            .. " (live " .. tostring(live) .. " via " .. tostring(source) .. ")"
    end
    local parts = {}
    for _, child in ipairs(req.anyOf or req.allOf) do parts[#parts + 1] = RequirementText(child) end
    return (req.anyOf and "anyOf(" or "allOf(") .. table.concat(parts, ", ") .. ")"
end

local function BuildLine()
    local ok, version, build, _, interface = pcall(GetBuildInfo)
    if not ok then return "unreadable" end
    return tostring(version) .. "." .. tostring(build) .. " interface=" .. tostring(interface)
end

-- Cached values print as they are; a value not read yet prints a live read that caches nothing.
local function AppendModule(lines, entry, inactive)
    local suffix = inactive and "  inactive" or ""
    lines[#lines + 1] = "forever module=" .. entry.key .. "  active=" .. tostring(NTA.activeModule == entry.module)
        .. (entry.hasForm and ("  bear=" .. tostring(Forever.BearForm())) or "")
        .. "  spellsReady=" .. tostring(spellbookSeen or Gate.SpellsReady()) .. suffix
    for _, alert in ipairs(entry.module.alerts) do
        local spellID = Rank(alert, false)
        local rank = rankRead[alert] and tostring(spellID) or ("unread(live=" .. tostring(spellID) .. ")")
        local usable = "-"
        if alert.usable then
            local cached = usableCache[alert]
            if cached == nil then
                cached = "unread(live=" .. (spellID and tostring(UsableNow(alert, spellID)) or "no-rank") .. ")"
            end
            usable = alert.usable .. ":" .. tostring(cached)
        end
        lines[#lines + 1] = "  " .. alert.key .. "  requires=" .. RequirementText(alert.requires)
            .. "  rank=" .. rank
            .. "  form=" .. (alert.form and (alert.form .. ":" .. tostring(Forever.BearForm())) or "-")
            .. "  usable=" .. usable
            .. "  last=" .. tostring(resolution[alert] or "unread") .. suffix
    end
end

function Forever.DebugLines()
    local lines = {}
    local state = Gate.state or {}
    local class = PlayerClass()
    local classInfo = class and Gate.CLASSES[class]
    lines[#lines + 1] = "forever camelot=" .. tostring(projectID == camelotID) .. "  project=" .. tostring(projectID)
        .. "  build=" .. BuildLine()
    local main = Gate.MainTabID()
    lines[#lines + 1] = "forever gate tank=" .. tostring(Gate.IsTank()) .. "  main=" .. tostring(main)
        .. (main and classInfo and (" (" .. tostring(classInfo.names[main]) .. ")") or "")
        .. "  read=" .. tostring(state.isTank) .. "  reason=" .. tostring(state.reason)
        .. "  event=" .. tostring(state.event)
    local okDiag, d = pcall(Gate.Diagnose)
    if okDiag and type(d) == "table" then
        local decision = d.decision or {}
        lines[#lines + 1] = "forever class=" .. tostring(d.class) .. "  config=" .. tostring(d.configID)
            .. " (" .. tostring(d.configSource) .. ")  tree=" .. tostring(d.treeID)
            .. "  populated=" .. tostring(d.populated) .. "  staged=" .. tostring(d.staged)
            .. "  unspent=" .. tostring(d.unspent) .. "  decision=" .. tostring(decision.isTank)
            .. "/" .. tostring(decision.reason)
        lines[#lines + 1] = "forever points currency: " .. TabLine(d.byCurrency, classInfo)
            .. ((not d.byCurrency and d.currencyMeta) and ("  (" .. tostring(d.currencyMeta.reason) .. ")") or "")
        lines[#lines + 1] = "forever points nodes: " .. TabLine(d.byNodes, classInfo)
            .. "  unreadable=" .. tostring(d.nodeMeta and (d.nodeMeta.unreadable or d.nodeMeta.reason))
    else
        lines[#lines + 1] = "forever diagnose failed: " .. tostring(d)
    end
    local entry = Forever.selected
    if entry then
        AppendModule(lines, entry, false)
    elseif Gate.IsTank() == true then
        lines[#lines + 1] = "forever module=none: this build has no Forever alerts for the main tree"
    elseif state.reason == "class_cannot_tank" or (Gate.lastKnown and Gate.lastKnown.reason == "class_cannot_tank") then
        lines[#lines + 1] = "forever module=none: " .. tostring(class) .. " has no Forever tank alerts"
    else
        lines[#lines + 1] = "forever module=none: gate closed"
    end
    -- With no module selected the class's alerts still print, read live and marked inactive.
    local info = class and Forever.classes[class]
    if not entry and info then
        for _, other in ipairs(info.modules) do AppendModule(lines, other, true) end
    end
    lines[#lines + 1] = "forever voices pending=" .. (#Forever.pendingVoices > 0 and table.concat(Forever.pendingVoices, ", ") or "none")
    return lines
end

local coreRunDebug = NTA.RunDebug
function NTA:RunDebug(...)
    if coreRunDebug then coreRunDebug(self, ...) end
    local ok, lines = pcall(Forever.DebugLines)
    if not ok then lines = { "forever debug failed: " .. tostring(lines) } end
    for _, line in ipairs(lines) do Msg(line) end
    local logger = Logger()
    if logger then pcall(logger.Log, logger, "snap", "%s", table.concat(lines, "\n")) end
end

local diagnostics = rawget(_G, "NemDiagnostics")
if type(diagnostics) == "table" and type(diagnostics.RegisterAlertSnapshotProvider) == "function" then
    diagnostics:RegisterAlertSnapshotProvider("NemTankAlertsForever", function(diag)
        for _, line in ipairs(Forever.DebugLines()) do diag:Log("snap", "%s", line) end
    end)
end
