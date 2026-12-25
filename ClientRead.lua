-- Nem: Tank Alerts — Unified Fail-Closed Client Reader
-- Owns Patch 12.1+ secret-value guards, protected scalar/field readers,
-- deterministic clock injection, and raw cooldown reading across Retail and Forever.

local _, ns = ...
ns = type(ns) == "table" and ns or {}

local CR = {}
ns.ClientRead = CR

local type = type
local pcall = pcall
local rawget = rawget
local math_huge = math.huge
local math_max = math.max
local math_min = math.min

local function IndexField(record, key)
    return record[key]
end
CR.IndexField = IndexField

-- A failed or absent secret check is itself unreadable. Callers never interpret
-- an unavailable secrecy predicate as non-secret (strictly fail-closed).
local function IsSecret(value)
    if type(issecretvalue) ~= "function" then return true end
    local ok, result = pcall(issecretvalue, value)
    if not ok then return true end
    if result == false then return false end
    return true
end
CR.IsSecret = IsSecret

local function CanAccess(value)
    if IsSecret(value) then return false end
    local fn = rawget(_G, "canaccessvalue")
    if type(fn) == "function" then
        local ok, allowed = pcall(fn, value)
        return ok and allowed == true
    end
    return true
end
CR.CanAccess = CanAccess

local function PlainNumber(value)
    if IsSecret(value) then return nil end
    if type(value) ~= "number" then return nil end
    if value ~= value or value == math_huge or value == -math_huge then return nil end
    return value
end
CR.PlainNumber = PlainNumber

local function PlainString(value)
    if IsSecret(value) or type(value) ~= "string" then return nil end
    return value
end
CR.PlainString = PlainString

local function PlainNonEmptyString(value)
    local plain = PlainString(value)
    if plain == nil or plain == "" then return nil end
    return plain
end
CR.PlainNonEmptyString = PlainNonEmptyString

local function AccessibleString(value)
    local plain = PlainNonEmptyString(value)
    if plain == nil or not CanAccess(plain) then return nil end
    return plain
end
CR.AccessibleString = AccessibleString

local function PlainBoolean(value)
    if IsSecret(value) then return nil end
    if type(value) ~= "boolean" then return nil end
    return value
end
CR.PlainBoolean = PlainBoolean

local function PlainTable(value)
    if IsSecret(value) or type(value) ~= "table" then return nil end
    return value
end
CR.PlainTable = PlainTable

-- ok=false means the read failed or produced a secret, distinct from a readable nil field.
local function SafeField(record, key)
    if IsSecret(record) then return nil, false end
    local kind = type(record)
    if kind ~= "table" and kind ~= "userdata" then return nil, false end
    local ok, value = pcall(IndexField, record, key)
    if not ok or IsSecret(value) then return nil, false end
    return value, true
end
CR.SafeField = SafeField

local function SafeTypedField(record, key, expectedType)
    local value, ok = SafeField(record, key)
    if not ok then return nil, false end
    if expectedType and type(value) ~= expectedType then return nil, false end
    return value, true
end
CR.SafeTypedField = SafeTypedField

local function SafeCall(fn, ...)
    if type(fn) ~= "function" then return false end
    return pcall(fn, ...)
end
CR.SafeCall = SafeCall

local function SafeBooleanCall(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, value = pcall(fn, ...)
    if not ok then return nil end
    return PlainBoolean(value)
end
CR.SafeBooleanCall = SafeBooleanCall

local function SafeNumberCall(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, value = pcall(fn, ...)
    if not ok then return nil end
    return PlainNumber(value)
end
CR.SafeNumberCall = SafeNumberCall

local function SafeStringCall(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, value = pcall(fn, ...)
    if not ok then return nil end
    return PlainString(value)
end
CR.SafeStringCall = SafeStringCall

local function SafeQuery(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, a, b = pcall(fn, ...)
    if not ok then return nil end
    return a, b
end
CR.SafeQuery = SafeQuery

local function Clamp(value, lo, hi, fallback)
    value = PlainNumber(value)
    if not value then return fallback end
    return math_max(lo, math_min(hi, value))
end
CR.Clamp = Clamp

local testClockProvider
local function SafeNow()
    local provider = testClockProvider or GetTime
    if type(provider) ~= "function" then return nil end
    local ok, value = pcall(provider)
    return ok and PlainNumber(value) or nil
end
CR.SafeNow = SafeNow

-- Deterministic simulator seam. Production never sets this provider.
function CR.SetClockForTests(provider)
    testClockProvider = type(provider) == "function" and provider or nil
end

local function CallDurationMethod(value, method)
    local fn, known = SafeField(value, method)
    if not known or type(fn) ~= "function" then return nil end
    local ok, result = pcall(fn, value)
    return ok and PlainNumber(result) or nil
end
CR.CallDurationMethod = CallDurationMethod

local function ReadDurationValue(value)
    local direct = PlainNumber(value)
    if direct then
        if direct < 0 then return nil, nil, true end
        return direct, nil, false
    end
    if IsSecret(value) then return nil, nil, false end
    local kind = type(value)
    if kind ~= "table" and kind ~= "userdata" then return nil, nil, false end

    local total = CallDurationMethod(value, "GetTotalDuration")
    local remaining = CallDurationMethod(value, "GetRemainingDuration")
    if (total and total < 0) or (remaining and remaining < 0) then return nil, nil, true end
    if not total then
        local startTime = CallDurationMethod(value, "GetStartTime")
        local endTime = CallDurationMethod(value, "GetEndTime")
        if startTime and endTime and endTime >= startTime then total = endTime - startTime end
    end
    if not total and not remaining then return nil, nil, false end
    return total, remaining, false
end
CR.ReadDurationValue = ReadDurationValue

local function ResetRawCooldown(out)
    out.ready = nil
    out.disabled = nil
    out.gcd = nil
    out.nonGCD = nil
    out.remaining = nil
    out.total = nil
    out.start = nil
    out.wakeAt = nil
    return out
end
CR.ResetRawCooldown = ResetRawCooldown

local function CooldownUnknownTiming(out, active, onGCD, decision)
    if active == true and onGCD == false then
        ResetRawCooldown(out)
        out.ready = false
        out.nonGCD = true
        return out, "cooldown-active"
    end
    return nil, decision
end
CR.CooldownUnknownTiming = CooldownUnknownTiming

function CR.ReadRawCooldown(spellID, cooldownEvent, out, captureFn)
    if not C_Spell or type(C_Spell.GetSpellCooldown) ~= "function" then return nil, "cooldown-api-missing" end
    local ok, info = pcall(C_Spell.GetSpellCooldown, spellID)
    if captureFn then captureFn(spellID, "cooldown", ok, info) end
    if not ok or IsSecret(info) or info == nil then return nil, "cooldown-record-unknown" end

    out = out or {}
    local enabledValue, enabledKnown = SafeField(info, "isEnabled")
    if not enabledKnown then return nil, "cooldown-enabled-unknown" end
    local enabled = PlainBoolean(enabledValue)
    if enabled == nil then return nil, "cooldown-enabled-unknown" end
    if not enabled then
        ResetRawCooldown(out)
        out.ready = false
        out.disabled = true
        return out, "cooldown-disabled"
    end

    -- isOnGCD is documented only in SPELL_UPDATE_COOLDOWN callback context.
    local onGCD
    if cooldownEvent then
        local gcdValue, gcdKnown = SafeField(info, "isOnGCD")
        if gcdKnown then onGCD = PlainBoolean(gcdValue) end
        if onGCD == true then
            ResetRawCooldown(out)
            out.gcd = true
            return out, "cooldown-gcd"
        end
    end

    -- Contradictory readable timing is malformed even with an inactive flag.
    -- Protected timing is different: the independent inactive proof still works.
    local durationValue, durationKnown = SafeField(info, "duration")
    local durationTotal, durationRemaining, invalidDuration
    if durationKnown then durationTotal, durationRemaining, invalidDuration = ReadDurationValue(durationValue) end
    if invalidDuration then return nil, "cooldown-duration-invalid" end

    -- Patch 12.1 exposes isActive as NeverSecret. A definite false proves the
    -- spell has no active cooldown even when the timing fields are protected.
    local activeValue, activeKnown = SafeField(info, "isActive")
    if not activeKnown then return nil, "cooldown-active-unknown" end
    local active
    if activeValue ~= nil then
        active = PlainBoolean(activeValue)
        if active == nil then return nil, "cooldown-active-unknown" end
        if active == false then
            ResetRawCooldown(out)
            out.ready = true
            out.remaining = 0
            out.total = 0
            out.start = 0
            return out, "cooldown-inactive"
        end
    end

    -- A matching cooldown event can prove the spell is cooling down without
    -- exposing its duration. Keep that definite false so the next ready edge
    -- can rearm its voice. No duration or expiry is invented.
    if not durationKnown then return CooldownUnknownTiming(out, active, onGCD, "cooldown-duration-unknown") end
    if not durationTotal and not durationRemaining then
        return CooldownUnknownTiming(out, active, onGCD, "cooldown-duration-unknown")
    end
    local total = durationTotal
    if total == 0 then
        ResetRawCooldown(out)
        out.ready = true
        out.remaining = 0
        out.total = total
        out.start = 0
        return out, "cooldown-zero"
    end

    local now = SafeNow()
    if not now then return CooldownUnknownTiming(out, active, onGCD, "cooldown-clock-unknown") end
    local remaining = durationRemaining
    local startTime
    if not remaining then
        local startValue, startKnown = SafeField(info, "startTime")
        if not startKnown then return CooldownUnknownTiming(out, active, onGCD, "cooldown-start-unknown") end
        startTime = PlainNumber(startValue)
        if not startTime or not total then return CooldownUnknownTiming(out, active, onGCD, "cooldown-start-unknown") end
        -- Blizzard's cooldown broadcaster uses start + duration and transports
        -- modRate separately for presentation. Timing is already in clock seconds.
        remaining = math_max(0, startTime + total - now)
    else
        local startValue, startKnown = SafeField(info, "startTime")
        startTime = startKnown and PlainNumber(startValue) or nil
    end
    ResetRawCooldown(out)
    out.ready = remaining <= 0
    out.nonGCD = onGCD == false
    out.remaining = remaining
    out.total = total
    out.start = startTime
    out.wakeAt = now + remaining
    return out, "cooldown-timing"
end
