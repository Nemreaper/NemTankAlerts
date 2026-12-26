-- Shared diagnostics collector for the Nem: Alerts suite.
--
-- Every Nem addon ships a byte-identical copy of this file; the first one loaded
-- creates the singleton and the rest reuse it, so one window holds the whole
-- session across all of them. Keep the copies in sync when editing.

local DIAG_VERSION  = 4   -- Version 4 unifies shared diagnostics and upgrades slash handlers by version
local DIAG_REVISION = 4   -- Revision 4 outranks legacy v4 rev 3 overlays regardless of load order

local existing = _G.NemDiagnostics
if existing and ((existing.version or 0) > DIAG_VERSION
    or ((existing.version or 0) == DIAG_VERSION and (existing.revision or 0) >= DIAG_REVISION)) then
    return
end

local Diag = existing or {}
_G.NemDiagnostics = Diag
Diag.version  = DIAG_VERSION
Diag.revision = DIAG_REVISION

local GetTime        = GetTime
local string_format  = string.format
local table_concat   = table.concat
local table_sort     = table.sort
local table_unpack   = unpack or rawget(table, "unpack")
local math_floor     = math.floor
local math_max       = math.max

local function IsSecret(value)
    if type(issecretvalue) ~= "function" then return false end
    local ok, secret = pcall(issecretvalue, value)
    if not ok then return true end
    return secret == true
end

local function PlainOrNil(value)
    if IsSecret(value) then return nil end
    local canAccess = _G.canaccessvalue
    if type(canAccess) == "function" then
        local ok, accessible = pcall(canAccess, value)
        if not ok or accessible ~= true then return nil end
    end
    if value == nil then return nil end
    return value
end

local function SafeText(value, fallback)
    if IsSecret(value) then return fallback end
    local canAccess = _G.canaccessvalue
    local hasAccessFn = type(canAccess) == "function"
    if hasAccessFn then
        local okAccess, accessible = pcall(canAccess, value)
        if not okAccess or accessible ~= true then return fallback end
    end
    if value == nil then return fallback end
    local okText, text = pcall(tostring, value)
    if not okText or IsSecret(text) or text == nil then return fallback end
    if hasAccessFn then
        local okTextAccess, textAccessible = pcall(canAccess, text)
        if not okTextAccess or textAccessible ~= true then return fallback end
    end
    return text
end

local function PlainString(value)
    local plain = PlainOrNil(value)
    if type(plain) ~= "string" then return nil end
    return plain
end

local function PlainNonEmpty(value)
    local plain = PlainString(value)
    if plain == nil or plain == "" then return nil end
    return plain
end

local function PlainNumber(value)
    local plain = PlainOrNil(value)
    if type(plain) ~= "number" then return nil end
    return plain
end

local formatArgs      = {}
local formatArgsInUse = false

local function FormatLog(fmt, ...)
    if IsSecret(fmt) then return "<restricted format>" end
    local canAccess = _G.canaccessvalue
    local hasAccessFn = type(canAccess) == "function"
    if hasAccessFn then
        local okFmt, fmtAccessible = pcall(canAccess, fmt)
        if not okFmt or fmtAccessible ~= true then
            return "<restricted format>"
        end
    end
    local n = select("#", ...)
    if n == 0 then
        return SafeText(fmt, "<restricted format>")
    end
    local useScratch = not formatArgsInUse and n <= 64
    local args
    if useScratch then
        formatArgsInUse = true
        args = formatArgs
    else
        args = {}
    end
    for i = 1, n do
        local v = select(i, ...)
        local restricted = IsSecret(v)
        if not restricted and hasAccessFn then
            local okAccess, accessible = pcall(canAccess, v)
            if not okAccess or accessible ~= true then
                restricted = true
            end
        end
        if restricted then
            args[i] = "<restricted>"
        elseif v == nil then
            args[i] = "nil"
        else
            local tv = type(v)
            if tv == "string" or tv == "number" then
                args[i] = v
            elseif tv == "boolean" then
                args[i] = v and "true" or "false"
            else
                args[i] = SafeText(v, "<restricted>")
            end
        end
    end
    local ok, msg = pcall(string_format, fmt, table_unpack(args, 1, n))
    if useScratch then
        for i = 1, n do
            args[i] = nil
        end
        formatArgsInUse = false
    end
    if ok then
        local text = SafeText(msg, nil)
        if text ~= nil then return text end
        return "<restricted>"
    end
    return SafeText(fmt, "<restricted format>")
end

local MAX_LINES  = 4000   -- Ring capacity; older lines roll off rather than grow forever.
local MAX_CHUNK  = 18000  -- Characters per page, so the edit box stays responsive.

-- ============================================================
-- Buffer
-- ============================================================
Diag.buf       = Diag.buf or {}
Diag.head      = Diag.head or 0
Diag.count     = Diag.count or 0
Diag.sources   = Diag.sources or {}
Diag.alertSnapshotProviders = Diag.alertSnapshotProviders or {}
if Diag.active == nil then Diag.active = false end
if Diag.verbose == nil then Diag.verbose = false end
if Diag.autoStart == nil then Diag.autoStart = true end
Diag.t0        = Diag.t0 or 0
Diag.dropped   = Diag.dropped or 0

local function Push(cat, msg, src)
    Diag.head = (Diag.head % MAX_LINES) + 1
    if Diag.count < MAX_LINES then
        Diag.count = Diag.count + 1
    else
        Diag.dropped = Diag.dropped + 1
    end
    local slot = Diag.buf[Diag.head]
    if type(slot) ~= "table" then
        slot = {}
        Diag.buf[Diag.head] = slot
    end
    slot.t   = GetTime() - Diag.t0
    slot.cat = SafeText(cat, "log")
    slot.msg = SafeText(msg, "<restricted>")
    slot.src = SafeText(src, "core")
end

-- Oldest entry first, so iteration order matches reading order.
local function Each(fn)
    local n = Diag.count
    if n == 0 then return end
    local start = (Diag.count == MAX_LINES) and Diag.head or 0
    for i = 1, n do
        local idx = ((start + i - 1) % MAX_LINES) + 1
        local e = Diag.buf[idx]
        if e then fn(e) end
    end
end

-- ============================================================
-- Public API for addons
-- ============================================================

-- Declare an addon so the session header lists it. Returns a source-tagged logger.
function Diag:RegisterSource(name, version, short)
    local safeName = SafeText(name, nil)
    if safeName ~= nil then
        self.sources[safeName] = SafeText(version, "?")
    end
    return self:GetLogger(SafeText(short, safeName or "core"))
end

-- Providers own addon-specific state discovery and emit rows in one shared shape:
-- key shown active available known armed readyIn duration mode charges=current/max.
function Diag:RegisterAlertSnapshotProvider(name, provider)
    if type(name) ~= "string" or name == "" or type(provider) ~= "function" then return false end
    self.alertSnapshotProviders[name] = provider
    return true
end

local function ConfigureLogger(logger, src)
    logger.src = src
    logger.Log = function(_, cat, fmt, ...)
        if not Diag.active then return end
        Push(SafeText(cat, "log"), FormatLog(fmt, ...), src)
    end
    logger.Debug = function(_, cat, fmt, ...)
        if not Diag.active or not Diag.verbose then return end
        Push(SafeText(cat, "dbg"), FormatLog(fmt, ...), src)
    end
    logger.Mark = function(_, text) Diag:Mark(text, src) end
    logger.Snapshot = function(_, label, tbl) Diag:Snapshot(label, tbl, src) end
    -- Lets a hot call site skip building its arguments at all when no session is running.
    logger.IsActive = function() return Diag.active end
    return logger
end

-- Logger bound to one addon, so its lines can be filtered out of a busy session.
-- Reconfigure an existing table in place so upgrades repair already-cached loggers.
function Diag:GetLogger(src)
    src = SafeText(src, "core")
    self.loggers = self.loggers or {}
    local logger = self.loggers[src]
    if type(logger) ~= "table" then logger = {} end
    ConfigureLogger(logger, src)
    self.loggers[src] = logger
    return logger
end

for source, logger in pairs(Diag.loggers or {}) do
    if type(logger) == "table" then ConfigureLogger(logger, SafeText(source, "core")) end
end

function Diag:IsActive() return self.active end

-- Always-captured line.
function Diag:Log(cat, fmt, ...)
    if not self.active then return end
    -- Legacy pre-rev2 singletons own an unreachable local event frame registered
    -- globally on PLAYER_SPECIALIZATION_CHANGED that calls Diag:Log("evt", event).
    -- Drop that unfiltered call when our player-scoped spec driver owns the event.
    if self.suppressLegacySpecLog and select("#", ...) == 0
        and PlainString(cat) == "evt" and PlainString(fmt) == "PLAYER_SPECIALIZATION_CHANGED" then
        return
    end
    Push(SafeText(cat, "log"), FormatLog(fmt, ...))
end

-- Captured only under /nemdiag verbose, for high-volume detail.
function Diag:Debug(cat, fmt, ...)
    if not self.active or not self.verbose then return end
    Push(SafeText(cat, "dbg"), FormatLog(fmt, ...))
end

-- Operator-placed marker; this is what makes a log readable without context.
function Diag:Mark(text, src)
    if not self.active then self:Start("mark") end
    Push("MARK", "<<< " .. SafeText(text, "<restricted>") .. " >>>", src)
end

-- Dump a flat table as sorted key=value pairs under one label.
function Diag:Snapshot(label, tbl, src)
    if not self.active then return end
    local safeLabel = SafeText(label, "snapshot")
    local plainTable = PlainOrNil(tbl)
    if type(plainTable) ~= "table" then Push("snap", safeLabel .. ": <not a table>", src) return end
    local entries = {}
    local iterated = pcall(function()
        for key in pairs(plainTable) do
            local keyText = SafeText(key, nil)
            if keyText ~= nil then entries[#entries + 1] = { key = key, text = keyText } end
        end
    end)
    if not iterated then Push("snap", safeLabel .. ": <restricted table>", src) return end
    table_sort(entries, function(a, b) return a.text < b.text end)
    local parts = {}
    for _, entry in ipairs(entries) do
        local ok, value = pcall(function() return plainTable[entry.key] end)
        if not ok or IsSecret(value) then
            parts[#parts + 1] = entry.text .. "=<restricted>"
        else
            local accessible = PlainOrNil(value)
            if accessible == nil then
                parts[#parts + 1] = entry.text .. "=<restricted>"
            else
                local valueType = type(accessible)
                if valueType ~= "table" and valueType ~= "function" then
                    parts[#parts + 1] = entry.text .. "=" .. SafeText(accessible, "<restricted>")
                end
            end
        end
    end
    Push("snap", safeLabel .. ": " .. table_concat(parts, " "), src)
end

-- ============================================================
-- Session header
-- ============================================================
-- 12.1+ can answer these reads with a protected value, and a header line must never throw or print one.
local function ReadPlain(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, a, b = pcall(fn, ...)
    if not ok then return nil end
    return PlainOrNil(a), PlainOrNil(b)
end

local function ReadPlainBool(fn, ...)
    local v = ReadPlain(fn, ...)
    if type(v) ~= "boolean" then return nil end
    return v
end

local function ReadCombatText()
    local combat = ReadPlainBool(UnitAffectingCombat, "player")
    if combat == nil then return "unknown" end
    return combat and "true" or "false"
end

local function TableFn(tbl, member)
    tbl = PlainOrNil(tbl)
    if type(tbl) ~= "table" then return nil end
    local ok, fn = pcall(function() return tbl[member] end)
    if ok and type(fn) == "function" then return fn end
    return nil
end

-- The 12.x namespace is preferred member by member; the globals survive only as a fallback.
local function SpecFn(member, legacy)
    local fn = TableFn(C_SpecializationInfo, member)
    if fn then return fn end
    if type(legacy) == "function" then return legacy end
    return nil
end

local function HeaderLines(reason)
    local out = {}
    local function add(s) out[#out + 1] = s end

    local buildOk, ver, build, _, iface
    if type(GetBuildInfo) == "function" then
        buildOk, ver, build, _, iface = pcall(GetBuildInfo)
    end
    if not buildOk then ver, build, iface = nil, nil, nil end
    add(string_format("=== Nem Diagnostics v%d === session start (%s)", DIAG_VERSION, SafeText(reason, "manual")))
    local whenOk, whenText = pcall(date, "%Y-%m-%d %H:%M:%S")
    add("When:   " .. (whenOk and SafeText(whenText, "?") or "?"))
    add(string_format("Client: %s build %s interface %s",
        SafeText(ver, "?"), SafeText(build, "?"), SafeText(iface, "?")))

    local regional = ReadPlainBool(_G.RegionalUniqueNamesEnabled)
    local unmodFirst, unmodSecond = ReadPlain(_G.UnitNameUnmodified, "player")
    local unitFirst, unitSecond = ReadPlain(UnitName, "player")
    local firstName = PlainNonEmpty(unmodFirst) or PlainNonEmpty(unitFirst)
    local surname = PlainNonEmpty(unmodSecond)
    if regional == true and surname == nil then
        surname = PlainNonEmpty(unitSecond)
    end
    local realm = PlainString((ReadPlain(GetRealmName)))

    local charId
    if regional == true then
        if firstName ~= nil and surname ~= nil then
            charId = firstName .. " " .. surname
        else
            charId = firstName or "?"
        end
        if realm ~= nil and realm ~= "" then
            charId = charId .. "-" .. realm
        end
    else
        charId = firstName or "?"
        if realm == nil then
            charId = charId .. "-?"
        elseif realm ~= "" then
            charId = charId .. "-" .. realm
        end
    end

    local className, classToken = ReadPlain(UnitClass, "player")
    local class = PlainNonEmpty(className) or PlainNonEmpty(classToken) or "?"
    local lvl = PlainNumber((ReadPlain(UnitLevel, "player")))
    local lvlText = lvl ~= nil and tostring(lvl) or "?"
    add(string_format("Char:   %s  level %s  %s", charId, lvlText, class))

    local specLine = "Spec:   <none>"
    local idx = PlainNumber((ReadPlain(SpecFn("GetSpecialization", GetSpecialization))))
    if idx ~= nil then
        local specID, specName = ReadPlain(SpecFn("GetSpecializationInfo", GetSpecializationInfo), idx)
        if specID ~= nil or specName ~= nil then
            specLine = string_format("Spec:   %s (%s)", SafeText(specName, "?"), SafeText(specID, "?"))
        end
    end
    -- GetSubTreeInfo takes (configID, subTreeID); a header line must never throw,
    -- so every talent-API touch here is pcall'd and falls back to the raw ID.
    local getHeroSpec = TableFn(C_ClassTalents, "GetActiveHeroTalentSpec")
    if getHeroSpec then
        local heroID = ReadPlain(getHeroSpec)
        if heroID ~= nil and heroID ~= false and heroID ~= 0 then
            local heroName = heroID
            local getConfigID = TableFn(C_ClassTalents, "GetActiveConfigID")
            local getSubTreeInfo = TableFn(C_Traits, "GetSubTreeInfo")
            if getConfigID and getSubTreeInfo then
                local configID = ReadPlain(getConfigID)
                if configID ~= nil and configID ~= false then
                    local info = ReadPlain(getSubTreeInfo, configID, heroID)
                    if type(info) == "table" then
                        local infoName = PlainNonEmpty((ReadPlain(function(t) return t.name end, info)))
                        if infoName ~= nil then heroName = infoName end
                    end
                end
            end
            specLine = specLine .. "  hero=" .. SafeText(heroName, "?")
        end
    end
    add(specLine)

    local inRaid = ReadPlainBool(IsInRaid)
    local inGroup = ReadPlainBool(IsInGroup)
    local groupSize = PlainNumber((ReadPlain(GetNumGroupMembers)))
    local groupSizeText = groupSize ~= nil and tostring(groupSize) or "?"
    local group
    if inRaid == true then
        group = "raid " .. groupSizeText
    elseif inGroup == true then
        group = "party " .. groupSizeText
    elseif inRaid == false and inGroup == false then
        group = "solo"
    else
        group = "unknown"
    end
    add(string_format("Group:  %s   combat=%s", group, ReadCombatText()))

    local names = {}
    for n in pairs(Diag.sources) do names[#names + 1] = n end
    table_sort(names)
    local parts = {}
    for _, n in ipairs(names) do parts[#parts + 1] = n .. " " .. SafeText(Diag.sources[n], "?") end
    add("Addons: " .. (#parts > 0 and table_concat(parts, ", ") or "<none registered>"))
    add(string_format("Mode:   verbose=%s auto-start=%s", tostring(Diag.verbose), tostring(Diag.autoStart)))
    add("--------------------------------------------------------------")
    return out
end

-- ============================================================
-- Session control
-- ============================================================
function Diag:Start(reason)
    self.active = true
    self.t0     = GetTime()
    self.head, self.count, self.dropped = 0, 0, 0
    for _, line in ipairs(HeaderLines(reason)) do Push("hdr", line) end
end

function Diag:Stop()
    if not self.active then return end
    Push("hdr", "--------------------------------------------------------------")
    Push("hdr", string_format("=== session end after %.1fs, %d lines ===", GetTime() - self.t0, self.count))
    self.active = false
end

-- Toggles the session, not the window; ToggleWindow() is the one that shows and hides.
function Diag:Toggle()
    if self.active then self:Stop() else self:Start("manual") end
    return self.active
end

function Diag:Clear()
    self.head, self.count, self.dropped = 0, 0, 0
    self.buf = {}
    -- Clearing must also drop the carried-over session, or the window still shows it.
    self.previous, self.previousSavedAt = nil, nil
    if type(NemDiagnosticsDB) == "table" then NemDiagnosticsDB.previous = nil end
end

-- ============================================================
-- Rendering
-- ============================================================
local function FormatEntry(e)
    if e.cat == "hdr" then return e.msg end
    return string_format("[%7.2f] %-4s %-4s %s", e.t, e.src, e.cat, e.msg)
end

-- Exposed rather than local so the log can be asserted on without building the UI.
function Diag:RenderPages()
    local lines, hidden = {}, 0
    local only = Diag.filter

    -- A reload wipes the live buffer, so last session is carried in ahead of it.
    local prev = self.previous
    if prev and #prev > 0 and not self.hidePrevious then
        lines[#lines + 1] = string_format("########## PREVIOUS SESSION (saved %s) ##########",
            tostring(self.previousSavedAt or "?"))
        for _, line in ipairs(prev) do lines[#lines + 1] = line end
        lines[#lines + 1] = "########## END PREVIOUS SESSION -- /nemdiag prev to hide ##########"
        lines[#lines + 1] = ""
    end

    Each(function(e)
        if e.cat == "hdr" then
            lines[#lines + 1] = e.msg
        elseif only and e.src ~= only and e.cat ~= "MARK" then
            hidden = hidden + 1
        else
            lines[#lines + 1] = FormatEntry(e)
        end
    end)
    if only then
        table.insert(lines, 1, string_format("(filtered to '%s'; %d lines from other sources hidden)", only, hidden))
    end
    if Diag.dropped > 0 then
        table.insert(lines, 1, string_format("(%d earlier lines rolled off the buffer)", Diag.dropped))
    end
    if #lines == 0 then lines[1] = "(no diagnostics collected yet -- /nemdiag start to begin)" end

    local pages, cur, len = {}, {}, 0
    for _, line in ipairs(lines) do
        local l = #line + 1
        if len + l > MAX_CHUNK and #cur > 0 then
            pages[#pages + 1] = table_concat(cur, "\n")
            cur, len = {}, 0
        end
        cur[#cur + 1] = line
        len = len + l
    end
    if #cur > 0 then pages[#pages + 1] = table_concat(cur, "\n") end
    return pages
end

-- ============================================================
-- Persistence
-- ============================================================
-- Kept as rendered strings: the point is pasting a session out, not resuming it.
local MAX_PERSIST = 2500

local function CleanPersistedLine(value)
    value = PlainString(value)
    if value == nil or value:find("%z") then return nil end
    if #value <= MAX_CHUNK then return value end
    return value:sub(1, MAX_CHUNK - 16) .. " ...<truncated>"
end

function Diag:SaveStore()
    if type(NemDiagnosticsDB) ~= "table" then NemDiagnosticsDB = {} end
    local lines = {}
    Each(function(e) lines[#lines + 1] = FormatEntry(e) end)

    if #lines > MAX_PERSIST then
        local retained = MAX_PERSIST - 1
        local trimmed = { string_format("(%d older lines dropped when saving)", #lines - retained) }
        for i = #lines - retained + 1, #lines do trimmed[#trimmed + 1] = lines[i] end
        lines = trimmed
    end

    for index, line in ipairs(lines) do lines[index] = CleanPersistedLine(line) or "<invalid line dropped>" end

    if #lines > 0 then
        NemDiagnosticsDB.previous = lines
        local whenOk, whenText = pcall(date, "%Y-%m-%d %H:%M:%S")
        NemDiagnosticsDB.savedAt  = whenOk and SafeText(whenText, "?") or "?"
    end
    NemDiagnosticsDB.settings  = { verbose = self.verbose, autoStart = self.autoStart }
end

function Diag:LoadStore()
    if type(self.verbose) ~= "boolean" then self.verbose = false end
    if type(self.autoStart) ~= "boolean" then self.autoStart = true end
    self.previous, self.previousSavedAt = nil, nil
    if type(NemDiagnosticsDB) ~= "table" then return false end

    local previous = NemDiagnosticsDB.previous
    local cleaned = {}
    if type(previous) == "table" then
        for index = 1, MAX_PERSIST do
            local value = previous[index]
            if value == nil then break end
            local line = CleanPersistedLine(value)
            if line then cleaned[#cleaned + 1] = line end
        end
    end
    if #cleaned > 0 then
        self.previous = cleaned
        local savedAt = PlainString(NemDiagnosticsDB.savedAt)
        if savedAt ~= nil and #savedAt <= 64 and not savedAt:find("%z") then
            self.previousSavedAt = savedAt
        end
    end

    local s = NemDiagnosticsDB.settings
    if type(s) == "table" then
        if type(s.verbose) == "boolean" then self.verbose = s.verbose end
        if type(s.autoStart) == "boolean" then self.autoStart = s.autoStart end
    end

    NemDiagnosticsDB.previous = self.previous
    NemDiagnosticsDB.savedAt = self.previous and self.previousSavedAt or nil
    NemDiagnosticsDB.settings = { verbose = self.verbose, autoStart = self.autoStart }
    return true
end

if existing and Diag.storeLoaded then Diag:LoadStore() end

-- ============================================================
-- Window
-- ============================================================
local win

local function BuildWindow()
    local f = CreateFrame("Frame", "NemDiagnosticsFrame", UIParent, "BackdropTemplate")
    f:SetSize(760, 500)
    f:SetPoint("CENTER")
    f:SetFrameStrata("DIALOG")
    f:SetMovable(true); f:SetResizable(true); f:EnableMouse(true)
    f:SetClampedToScreen(true)
    if f.SetResizeBounds then f:SetResizeBounds(460, 260) end
    f:SetBackdrop({
        bgFile   = "Interface\\DialogFrame\\UI-DialogBox-Background",
        edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
        tile = true, tileSize = 32, edgeSize = 32,
        insets = { left = 11, right = 12, top = 12, bottom = 11 },
    })
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    tinsert(UISpecialFrames, "NemDiagnosticsFrame")

    local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOP", f, "TOP", 0, -16)
    title:SetText("Nem Diagnostics")

    local status = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    status:SetPoint("TOPLEFT", f, "TOPLEFT", 18, -42)
    f.status = status

    local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", f, "TOPRIGHT", -6, -6)

    local sf = CreateFrame("ScrollFrame", nil, f, "InputScrollFrameTemplate")
    sf:SetPoint("TOPLEFT", f, "TOPLEFT", 18, -60)
    sf:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -32, 46)
    if sf.CharCount then sf.CharCount:Hide() end
    local box = sf.EditBox
    box:SetMaxLetters(0)
    box:SetFontObject("ChatFontSmall")
    box:SetAutoFocus(false)
    box:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    f.box, f.scroll = box, sf

    local function MakeButton(text, width, point, rel, relPoint, x, y, onClick)
        local b = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        b:SetSize(width, 22)
        b:SetPoint(point, rel, relPoint, x, y)
        b:SetText(text)
        b:SetScript("OnClick", onClick)
        return b
    end

    f.prevBtn = MakeButton("<", 30, "BOTTOMLEFT", f, "BOTTOMLEFT", 18, 16, function()
        Diag:ShowPage(f.page - 1)
    end)
    f.nextBtn = MakeButton(">", 30, "LEFT", f.prevBtn, "RIGHT", 4, 0, function()
        Diag:ShowPage(f.page + 1)
    end)
    MakeButton("Select All", 90, "LEFT", f.nextBtn, "RIGHT", 8, 0, function()
        f.box:SetFocus(); f.box:HighlightText()
    end)
    MakeButton("Clear", 70, "BOTTOMRIGHT", f, "BOTTOMRIGHT", -32, 16, function()
        Diag:Clear(); Diag:Refresh()
    end)

    -- Resize grip, so a long log can be read without paging as much.
    local grip = CreateFrame("Button", nil, f)
    grip:SetSize(16, 16)
    grip:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -6, 6)
    grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
    grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
    grip:SetScript("OnMouseDown", function() f:StartSizing("BOTTOMRIGHT") end)
    grip:SetScript("OnMouseUp", function() f:StopMovingOrSizing() end)

    f.page = 1
    return f
end

function Diag:ShowPage(index)
    if not win then return end
    local pages = win.pages or {}
    local n = math_max(#pages, 1)
    index = math_max(1, math_floor(index or 1))
    if index > n then index = n end
    win.page = index
    win.box:SetText(pages[index] or "")
    win.box:SetCursorPosition(0)
    win.status:SetText(string_format("page %d/%d   %d lines   active=%s   verbose=%s",
        index, n, self.count, tostring(self.active), tostring(self.verbose)))
    win.prevBtn:SetEnabled(index > 1)
    win.nextBtn:SetEnabled(index < n)
end

function Diag:Refresh()
    if not win then return end
    win.pages = self:RenderPages()
    self:ShowPage(win.page or 1)
end

function Diag:Show()
    if not win then win = BuildWindow() end
    win:Show()
    self:Refresh()
end

-- Shows and hides the window only; Toggle() is the one that starts and stops a session.
function Diag:ToggleWindow()
    if win and win:IsShown() then win:Hide() else self:Show() end
end

-- ============================================================
-- Automatic capture
-- ============================================================
local function RegisterSpecEvent(frame)
    if type(frame.UnregisterEvent) == "function" then
        pcall(frame.UnregisterEvent, frame, "PLAYER_SPECIALIZATION_CHANGED")
    end
    local unitOk = type(frame.RegisterUnitEvent) == "function"
        and pcall(frame.RegisterUnitEvent, frame, "PLAYER_SPECIALIZATION_CHANGED", "player")
    if not unitOk then
        pcall(frame.RegisterEvent, frame, "PLAYER_SPECIALIZATION_CHANGED")
    end
end

local function HandleSpecEvent(unitTarget)
    if IsSecret(unitTarget) then return end
    if unitTarget ~= nil and PlainString(unitTarget) ~= "player" then return end
    if not Diag.active then return end
    Push("evt", "PLAYER_SPECIALIZATION_CHANGED")
end

local function RegisterDriverEvents(frame)
    for _, ev in ipairs({
        "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "PLAYER_DEAD",
        "PLAYER_ALIVE", "PLAYER_UNGHOST",
        "ADDON_LOADED", "PLAYER_LOGOUT",
    }) do
        pcall(frame.RegisterEvent, frame, ev)
    end
    RegisterSpecEvent(frame)

    frame:SetScript("OnEvent", function(_, event, unitTarget)
        -- Saved variables appear per addon, so keep trying until one supplies the store.
        if event == "ADDON_LOADED" then
            if not Diag.storeLoaded then Diag.storeLoaded = Diag:LoadStore() end
            return
        end
        if event == "PLAYER_LOGOUT" then
            Diag:SaveStore()
            return
        end
        if event == "PLAYER_REGEN_DISABLED" then
            if Diag.autoStart and not Diag.active then Diag:Start("combat") end
            Diag:Log("evt", "COMBAT START")
            return
        end
        if event == "PLAYER_REGEN_ENABLED" then
            Diag:Log("evt", "COMBAT END")
            return
        end
        if event == "PLAYER_SPECIALIZATION_CHANGED" then
            HandleSpecEvent(unitTarget)
            return
        end
        Diag:Log("evt", SafeText(event, "<restricted>"))
    end)
end

local function RegisterSpecDriver(frame)
    RegisterSpecEvent(frame)
    frame:SetScript("OnEvent", function(_, event, unitTarget)
        if event == "PLAYER_SPECIALIZATION_CHANGED" then
            HandleSpecEvent(unitTarget)
        end
    end)
end

if not existing then
    local driver = CreateFrame("Frame")
    Diag.driver = driver
    RegisterDriverEvents(driver)
elseif type(Diag.driver) == "table" then
    RegisterDriverEvents(Diag.driver)
else
    -- Upgrading over a pre-rev2 singleton whose local driver frame is unreachable:
    -- suppress its unfiltered PLAYER_SPECIALIZATION_CHANGED log and own that event
    -- on a dedicated player-scoped frame without duplicating combat/logout hooks.
    Diag.suppressLegacySpecLog = true
    if type(Diag.specDriver) ~= "table" then
        Diag.specDriver = CreateFrame("Frame")
    end
    RegisterSpecDriver(Diag.specDriver)
end

-- ============================================================
-- Alert snapshot
-- ============================================================
-- Tracker state alone cannot show whether a ready alert reached the screen.
function Diag:AlertSnapshot(label)
    if not self.active then self:Start("snapshot") end
    local safeLabel = PlainNonEmpty(label)
    if safeLabel ~= nil then self:Mark(safeLabel) end

    local providerNames = {}
    for name, provider in pairs(self.alertSnapshotProviders) do
        if type(provider) == "function" then
            local safeName = SafeText(name, nil)
            if safeName ~= nil then providerNames[#providerNames + 1] = safeName end
        end
    end
    table_sort(providerNames)
    local inGroup = ReadPlainBool(IsInGroup)
    local groupText = inGroup == nil and "unknown" or (inGroup and "true" or "false")
    self:Log("snap", "combat=%s group=%s providers=%d",
        ReadCombatText(), groupText, #providerNames)
    for _, name in ipairs(providerNames) do
        self:Log("snap", "source=%s", name)
        local ok, err = pcall(self.alertSnapshotProviders[name], self)
        if not ok then self:Log("error", "snapshot provider %s failed: %s", name, SafeText(err, "<restricted>")) end
    end
end

-- ============================================================
-- Slash commands
-- ============================================================
if (Diag.slashVersion or 0) < DIAG_VERSION then
    Diag.slashRegistered = true
    Diag.slashVersion = DIAG_VERSION

    local function Msg(text)
        DEFAULT_CHAT_FRAME:AddMessage("|cff66ccffNem Diagnostics|r: " .. text)
    end

    SLASH_NEMDIAG1 = "/nemdiag"
    SLASH_NEMDIAG2 = "/nem"
    SlashCmdList.NEMDIAG = function(input)
        input = (input or ""):gsub("^%s+", ""):gsub("%s+$", "")
        local cmd, rest = input:match("^(%S*)%s*(.-)$")
        cmd = (cmd or ""):lower()

        if cmd == "" or cmd == "show" then
            Diag:Show()
        elseif cmd == "toggle" then
            Msg(Diag:Toggle() and "collecting." or "stopped.")
        elseif cmd == "start" then
            Diag:Start("manual"); Msg("collecting.")
        elseif cmd == "stop" then
            Diag:Stop(); Msg("stopped. /nemdiag to read it.")
        elseif cmd == "mark" then
            Diag:Mark(rest ~= "" and rest or "mark")
            Msg("marked.")
        elseif cmd == "clear" then
            Diag:Clear(); Diag:Refresh(); Msg("cleared.")
        elseif cmd == "verbose" then
            Diag.verbose = not Diag.verbose; Msg("verbose = " .. tostring(Diag.verbose))
        elseif cmd == "auto" then
            Diag.autoStart = not Diag.autoStart; Msg("auto-start on combat = " .. tostring(Diag.autoStart))
        elseif cmd == "only" then
            Diag.filter = (rest ~= "" and rest:lower()) or nil
            Diag:Refresh()
            Msg(Diag.filter and ("showing only '" .. Diag.filter .. "'") or "showing all sources.")
        elseif cmd == "all" then
            Diag.filter = nil; Diag:Refresh(); Msg("showing all sources.")
        elseif cmd == "prev" then
            Diag.hidePrevious = not Diag.hidePrevious
            Diag:Refresh()
            Msg("previous session " .. (Diag.hidePrevious and "hidden." or "shown."))
        elseif cmd == "sources" then
            local names = {}
            for n, v in pairs(Diag.sources) do names[#names + 1] = n .. " " .. tostring(v) end
            table_sort(names)
            Msg(#names > 0 and table_concat(names, ", ") or "no addons registered.")
        else
            Msg("commands: /nemdiag, toggle, start, stop, mark <text>, clear, verbose, auto, only <src>, all, prev, sources")
            Msg("aliases: /nems (start), /neme (end), /nemm <label> (mark), /nemc (clear), /nemd <label> (snapshot), /nemo (open)")
        end
    end

    local function Trim(text)
        return ((text or ""):gsub("^%s+", ""):gsub("%s+$", ""))
    end

    -- Standalone registrations; namespaced keys avoid clobbering another addon.
    SLASH_NEMDIAGSTART1 = "/nems"
    SlashCmdList.NEMDIAGSTART = function() Diag:Start("manual"); Msg("collecting.") end

    SLASH_NEMDIAGEND1 = "/neme"
    SlashCmdList.NEMDIAGEND = function() Diag:Stop(); Msg("stopped. /nemo to read it.") end

    SLASH_NEMDIAGCLEAR1 = "/nemc"
    SlashCmdList.NEMDIAGCLEAR = function() Diag:Clear(); Diag:Refresh(); Msg("cleared.") end

    SLASH_NEMDIAGOPEN1 = "/nemo"
    SlashCmdList.NEMDIAGOPEN = function() Diag:Show() end

    SLASH_NEMDIAGMARK1 = "/nemm"
    SlashCmdList.NEMDIAGMARK = function(input)
        local label = Trim(input)
        Diag:Mark(label ~= "" and label or "mark")
        Msg("marked.")
    end

    SLASH_NEMDIAGSNAP1 = "/nemd"
    SlashCmdList.NEMDIAGSNAP = function(input)
        Diag:AlertSnapshot(Trim(input))
        Msg("snapshot captured.")
    end
end
