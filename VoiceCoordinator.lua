-- Nem: Tank Alerts — Voice Coordinator & Cross-Addon V1 Voice Arbitration
-- Owns bounded cue durations, per-alert cooldowns, cross-addon peer deferral,
-- solo-world voice muting, pull-mute exemption classification, and one-shot audio wakes.

local _, ns = ...
ns = type(ns) == "table" and ns or {}

local CR = ns.ClientRead
local L = ns.L

local VC = {}
ns.VoiceCoordinator = VC

local ipairs, pairs = ipairs, pairs
local type, pcall, rawget, getmetatable = type, pcall, rawget, getmetatable
local math_max, math_min = math.max, math.min

local IsSecret = CR.IsSecret
local PlainNumber = CR.PlainNumber
local PlainString = CR.PlainString
local PlainBoolean = CR.PlainBoolean
local SafeNow = CR.SafeNow

local NTA_MEDIA = "Interface\\AddOns\\NemTankAlerts\\Media\\"
local NTA_FOREVER_MEDIA = "Interface\\AddOns\\NemTankAlerts\\Forever\\Media\\"

local VOICE_PRIO_LOW = 1
local VOICE_PRIO_NORMAL = 2
local VOICE_PRIO_HIGH = 3
local VOICE_PRIO_CRITICAL = 4

local VOICE_START_INTERVAL = 2.0
local VOICE_COOLDOWN_SECONDS = 4.0
local VOICE_CUE_DURATION_GUESS = 3.0

VC.PRIO_LOW = VOICE_PRIO_LOW
VC.PRIO_NORMAL = VOICE_PRIO_NORMAL
VC.PRIO_HIGH = VOICE_PRIO_HIGH
VC.PRIO_CRITICAL = VOICE_PRIO_CRITICAL
VC.START_INTERVAL = VOICE_START_INTERVAL
VC.COOLDOWN_SECONDS = VOICE_COOLDOWN_SECONDS
VC.CUE_DURATION_GUESS = VOICE_CUE_DURATION_GUESS

local peerVoice = {
    precedence = { pet = 4, tank = 3, healer = 2, dps = 1 },
    globals = {
        { global = "NemPetAlerts",    key = "pet" },
        { global = "NemHealerAlerts", key = "healer" },
        { global = "NemDPSAlerts",    key = "dps" },
    },
    pendingYield = 0.15,
    maxPendingRetries = 2,
    maxDefer = 10.0,
    reservations = {},
    pendingClaims = {},
}

local voice = {
    active = false,
    handle = nil,
    priority = 0,
    pendingPriority = 0,
    rank = nil,
    expectedEnd = 0,
    lastEnd = 0,
    lastStart = nil,
    generation = 0,
    combatStart = 0,
    combatStartUsed = false,
    perAlertLast = {},
}
VC.state = voice
VC.peer = peerVoice

local hooks = {
    getDB = false,
    getSoundPath = false,
    isTTSSound = false,
    getActivationTime = false,
    getSuppressUntil = false,
    onAudioDeadline = false,
    safeCall = false,
}

function VC.Configure(config)
    if type(config) ~= "table" then return end
    for key in pairs(hooks) do
        if config[key] ~= nil then hooks[key] = config[key] end
    end
end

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

local function SafeInvoke(label, fn, ...)
    if type(hooks.safeCall) == "function" then
        return hooks.safeCall(label, fn, ...)
    end
    if type(fn) ~= "function" then return false, nil end
    return pcall(fn, ...)
end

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
VC.VoiceCueDuration = VoiceCueDuration

local function VoiceTick(now)
    if voice.active and now >= voice.expectedEnd then
        voice.lastEnd = voice.expectedEnd
        voice.active = false
        voice.handle = nil
        voice.priority = 0
        voice.rank = nil
    end
end
VC.Tick = VoiceTick

local function VoiceStopCurrent(now)
    voice.pendingPriority = 0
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
VC.StopCurrent = VoiceStopCurrent

local function VoiceStart(path, name, priority, rank, now, markCombatWindow)
    local db = type(hooks.getDB) == "function" and hooks.getDB() or nil
    local channel = (type(db) == "table" and db.soundChannel) or "Master"
    local ok, played, handle = pcall(PlaySoundFile, path, channel)
    local willPlay = ok and PlainBoolean(played) or nil
    if willPlay ~= true then return false end
    voice.active = true
    voice.handle = PlainNumber(handle)
    voice.priority = priority or VOICE_PRIO_NORMAL
    voice.rank = rank
    voice.expectedEnd = now + VoiceCueDuration(path)
    voice.perAlertLast[name] = now
    voice.lastStart = now
    voice.generation = voice.generation + 1
    if markCombatWindow then voice.combatStartUsed = true end
    return true
end

-- Read-only cross-addon voice state contract (V1) shared across Pet, Tank, Healer, DPS.
function VC.GetManagedVoiceStateV1()
    local now = SafeNow() or 0
    VoiceTick(now)
    local busyUntil = math_max(voice.active and voice.expectedEnd or 0,
        voice.lastStart and (voice.lastStart + VOICE_START_INTERVAL) or 0)
    local isActive = busyUntil > now
    local activePriority = isActive and (PlainNumber(voice.priority) or 0) or 0
    local pendingPriority = PlainNumber(voice.pendingPriority) or 0
    return {
        apiMajor = 1,
        active = isActive,
        busyUntil = busyUntil,
        untilTime = busyUntil,
        deadline = busyUntil,
        generation = voice.generation,
        priority = activePriority,
        pendingPriority = pendingPriority,
        addonKey = "tank",
    }
end

local function DeferDeadline(now, priority)
    local ourPrio = PlainNumber(priority) or VOICE_PRIO_NORMAL
    local ourPrec = peerVoice.precedence.tank
    local activeDeadline, pendingDeadline
    for _, entry in ipairs(peerVoice.globals) do
        local peer = rawget(_G, entry.global)
        if not IsSecret(peer) and type(peer) == "table" then
            local method = rawget(peer, "GetManagedVoiceStateV1")
            if not IsSecret(method) and type(method) == "function" then
                local ok, info = pcall(method, peer)
                if ok and not IsSecret(info) and type(info) == "table" and getmetatable(info) == nil then
                    local major = PlainNumber(rawget(info, "apiMajor"))
                    local active = PlainBoolean(rawget(info, "active"))
                    local rawDeadline = PlainNumber(rawget(info, "busyUntil"))
                        or PlainNumber(rawget(info, "deadline"))
                        or PlainNumber(rawget(info, "untilTime"))
                    local generation = PlainNumber(rawget(info, "generation"))
                    if major == 1 and active ~= nil and rawDeadline ~= nil then
                        local deadline = rawDeadline
                        if generation and generation % 1 == 0 then
                            local prev = peerVoice.reservations[entry.key]
                            if not prev or prev.owner ~= peer or prev.generation ~= generation then
                                peerVoice.reservations[entry.key] = { owner = peer, generation = generation, deadline = deadline }
                            else
                                deadline = math_min(deadline, prev.deadline)
                            end
                        end
                        if active and deadline > now then
                            peerVoice.pendingClaims[entry.key] = nil
                            local bounded = math_min(deadline, now + peerVoice.maxDefer)
                            if not activeDeadline or bounded > activeDeadline then
                                activeDeadline = bounded
                            end
                        elseif not active then
                            local peerPending = PlainNumber(rawget(info, "pendingPriority")) or 0
                            if peerPending > 0 then
                                local peerKey = PlainString(rawget(info, "addonKey")) or entry.key
                                local peerPrec = peerVoice.precedence[peerKey] or peerVoice.precedence[entry.key] or 0
                                if peerPending > ourPrio or (peerPending == ourPrio and peerPrec > ourPrec) then
                                    local claim = peerVoice.pendingClaims[entry.key]
                                    if not claim or claim.owner ~= peer or claim.generation ~= generation
                                        or claim.pendingPriority ~= peerPending then
                                        claim = {
                                            owner = peer, generation = generation,
                                            pendingPriority = peerPending, count = 0,
                                        }
                                        peerVoice.pendingClaims[entry.key] = claim
                                    end
                                    if claim.count < peerVoice.maxPendingRetries then
                                        claim.count = claim.count + 1
                                        local yieldAt = now + peerVoice.pendingYield
                                        if not pendingDeadline or yieldAt < pendingDeadline then
                                            pendingDeadline = yieldAt
                                        end
                                    end
                                end
                            else
                                peerVoice.pendingClaims[entry.key] = nil
                            end
                        end
                    end
                end
            end
        end
    end
    return activeDeadline or pendingDeadline
end
VC.DeferDeadline = DeferDeadline

local function VoiceTryPlay(path, name, priority, rank, force, now)
    VoiceTick(now)
    -- Rank, priority, display mode and generic effect naming grant no bypass.
    local last = voice.perAlertLast[name]
    local deadline = math_max(voice.lastStart and voice.lastStart + VOICE_START_INTERVAL or 0,
        voice.active and voice.expectedEnd or 0, last and last + VOICE_COOLDOWN_SECONDS or 0)
    local peerDeadline = DeferDeadline(now, priority)
    if peerDeadline and peerDeadline > deadline then
        deadline = peerDeadline
    end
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
VC.CancelAudioWake = CancelAudioWake

local function ScheduleAudioWake(deadline)
    if not deadline then CancelAudioWake(); return end
    if audioWakeAt == deadline then return end
    CancelAudioWake()
    local now = SafeNow()
    if not now or deadline <= now or not C_Timer or type(C_Timer.After) ~= "function" then return end
    audioWakeAt = deadline
    local generation = audioGeneration
    local ok = SafeInvoke("audio:schedule", C_Timer.After, deadline - now, function()
        if generation ~= audioGeneration then return end
        audioWakeAt = nil
        if type(hooks.onAudioDeadline) == "function" then
            SafeInvoke("audio:deadline", hooks.onAudioDeadline)
        end
    end)
    if not ok then CancelAudioWake() end
end
VC.ScheduleAudioWake = ScheduleAudioWake

function VC.GetSnapshot()
    return Copy(voice)
end

function VC.ResetForTests()
    CancelAudioWake()
    if voice.active and voice.handle and type(StopSound) == "function" then pcall(StopSound, voice.handle) end
    voice.active = false
    voice.handle = nil
    voice.priority = 0
    voice.pendingPriority = 0
    voice.rank = nil
    voice.expectedEnd = 0
    voice.lastEnd = 0
    voice.lastStart = nil
    voice.generation = 0
    voice.combatStart = 0
    voice.combatStartUsed = false
    Wipe(voice.perAlertLast)
    Wipe(peerVoice.reservations)
    Wipe(peerVoice.pendingClaims)
end

local function IsSoloWorldMuted()
    local db = type(hooks.getDB) == "function" and hooks.getDB() or nil
    if not db or db.muteVoiceInSoloWorld ~= true then return false end
    local inInstFn, inGrpFn, inRaidFn = rawget(_G, "IsInInstance"), rawget(_G, "IsInGroup"), rawget(_G, "IsInRaid")
    if type(inInstFn) ~= "function" or type(inGrpFn) ~= "function" or type(inRaidFn) ~= "function" then
        return false
    end
    local okInst, inInst = pcall(inInstFn)
    local okGrp, inGrp = pcall(inGrpFn)
    local okRaid, inRaid = pcall(inRaidFn)
    if not okInst or not okGrp or not okRaid then return false end
    return PlainBoolean(inInst) == false and PlainBoolean(inGrp) == false and PlainBoolean(inRaid) == false
end
VC.IsSoloWorldMuted = IsSoloWorldMuted

function VC.IsPullMuteExempt(alert)
    if not alert then return true end
    if alert.kind == "power" or alert.kind == "ledger" or alert.kind == "override" then return true end
    if alert.usesCharges and alert.chargeMode == "cap" then return true end
    if (alert.priority or VOICE_PRIO_NORMAL) >= VOICE_PRIO_CRITICAL then return true end
    return false
end

function VC.TryPlaySound(name, priority, force, rank, semanticKey)
    if not name or name == "" or name == "None" or name == "Mute" then return false, nil, true end
    local db = type(hooks.getDB) == "function" and hooks.getDB() or nil
    if not db then return false, nil, true end
    local path = type(hooks.getSoundPath) == "function" and hooks.getSoundPath(name) or nil
    if not path or type(PlaySoundFile) ~= "function" then return false, nil, true end

    local now = SafeNow()
    if not now then return false end
    local suppressUntil = type(hooks.getSuppressUntil) == "function" and hooks.getSuppressUntil() or nil
    if suppressUntil and now < suppressUntil then return false, suppressUntil end
    local activationTime = type(hooks.getActivationTime) == "function" and hooks.getActivationTime() or 0
    if not rank and now - activationTime < 1.5 then return false, activationTime + 1.5 end
    local isTTS = type(hooks.isTTSSound) == "function" and hooks.isTTSSound(name) or false
    if isTTS then
        if db.voiceEnabled == false then return false, nil, true end
        if IsSoloWorldMuted() then return false, nil, true end
    end
    return VoiceTryPlay(path, semanticKey or name, priority, rank, force, now)
end

function VC.PreviewSound(name)
    if not name or name == "" or name == "None" or name == "Mute" then return false end
    local db = type(hooks.getDB) == "function" and hooks.getDB() or nil
    local path = type(hooks.getSoundPath) == "function" and hooks.getSoundPath(name) or nil
    if not path or type(PlaySoundFile) ~= "function" or not db then return false end
    local ok, played = pcall(PlaySoundFile, path, db.soundChannel or "Master")
    return ok and PlainBoolean(played) == true
end
