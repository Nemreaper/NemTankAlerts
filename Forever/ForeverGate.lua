local projectID, camelotID = rawget(_G, "WOW_PROJECT_ID"), rawget(_G, "WOW_PROJECT_CAMELOT")
if projectID == nil or projectID ~= camelotID then return end

-- Tank-variant detection for WoW Forever (interface 16001, build 1.60.1.70888).
-- Main talent tree = the tab with the most committed points; every tab tied for it must be a tank tab.
-- Event-driven only. Unreadable is UNKNOWN (nil), never false, and never replaces lastKnown.
-- Loads standalone (chunk args only) so the mock suite can drive it without the addon.

local _, ns = ...
ns = type(ns) == "table" and ns or {}

local Gate = {}
ns.ForeverGate = Gate
local addon = rawget(_G, "NemTankAlerts")
if type(addon) == "table" then addon.ForeverGate = Gate end

local TALENT_CURRENCY_ID = 3820   -- TraitCurrency 3820
local FIRST_TALENT_LEVEL = 10
local MAX_RANKS_PER_NODE = 5      -- largest maxRanks in the nine class trees

-- Owner policy: a tank tab tied with a healer or DPS tab is not a tank.
Gate.TIE_MIXED_IS_TANK = false

-- Tab group IDs from TraitNodeGroup / TraitNodeGroupXTraitNode at 70888, in tree order.
-- Only these three classes have a tank tab on Forever; every other class reads class_cannot_tank.
Gate.CLASSES = {
    DRUID   = { treeID = 1089, order = { 11328, 11347, 11340 },
                names = { [11328] = "Balance", [11347] = "Feral Combat", [11340] = "Restoration" },
                tank = { [11347] = true } },
    PALADIN = { treeID = 1100, order = { 11486, 11541, 11559 },
                names = { [11486] = "Holy", [11541] = "Protection", [11559] = "Retribution" },
                tank = { [11541] = true } },
    WARRIOR = { treeID = 1117, order = { 11650, 11657, 11670 },
                names = { [11650] = "Arms", [11657] = "Fury", [11670] = "Protection" },
                tank = { [11670] = true } },
}

local function IsSecret(value)
    if type(issecretvalue) ~= "function" then return true end
    local ok, result = pcall(issecretvalue, value)
    if not ok then return true end
    if result == false then return false end
    return true
end

local function Num(value)
    if IsSecret(value) or type(value) ~= "number" then return nil end
    return value
end

-- ok=false means the read itself failed or produced a secret, which is not the same as absent.
local function RawField(source, key)
    if IsSecret(source) or type(source) ~= "table" then return false end
    local ok, value = pcall(function() return source[key] end)
    if not ok or IsSecret(value) then return false end
    return true, value
end

local function Field(source, key)
    local ok, value = RawField(source, key)
    if not ok then return nil end
    return value
end

local function Call(fn, ...)
    if type(fn) ~= "function" then return false end
    return pcall(fn, ...)
end

local function Bool(fn, ...)
    local ok, value = Call(fn, ...)
    if not ok or IsSecret(value) or type(value) ~= "boolean" then return nil end
    return value
end

local function PlayerClass()
    local ok, _, classFile = Call(UnitClass, "player")
    if not ok or IsSecret(classFile) or type(classFile) ~= "string" then return nil end
    return classFile
end
Gate.PlayerClass = PlayerClass

local levelOverride
local function PlayerLevel()
    if levelOverride then return levelOverride end
    local ok, level = Call(UnitLevel, "player")
    return ok and Num(level) or nil
end

-- Active config: C_ClassTalents.GetActiveConfigID, then the Camelot spec-group fallback,
-- the same order Blizzard's Camelot ClassTalentsFrame uses.
local COMBAT_CONFIG_TYPES = { [1] = true, [4] = true }   -- Enum.TraitConfigType Combat, CamelotCombat

local function ValidateConfig(configID)
    if not (C_Traits and C_Traits.GetConfigInfo) then return nil, "no_GetConfigInfo" end
    local ok, info = Call(C_Traits.GetConfigInfo, configID)
    if not ok or info == nil then return nil, "config_info_unreadable" end
    local configType = Num(Field(info, "type"))
    if configType ~= nil and not COMBAT_CONFIG_TYPES[configType] then return nil, "not_combat_config" end
    local treeID = Num(Field(Field(info, "treeIDs"), 1))
    if treeID == nil then return nil, "config_tree_unreadable" end
    return treeID
end

function Gate.GetActiveConfigID()
    local candidates = {}
    if C_ClassTalents and C_ClassTalents.GetActiveConfigID then
        local ok, id = Call(C_ClassTalents.GetActiveConfigID)
        id = ok and Num(id) or nil
        if id and id > 0 then candidates[#candidates + 1] = { id, "active" } end
    end
    if C_SpecializationInfo and C_SpecializationInfo.GetActiveSpecGroup
        and C_SpecializationInfo.GetCombatConfigIDForSpecGroup then
        local okGroup, group = Call(C_SpecializationInfo.GetActiveSpecGroup)
        group = okGroup and Num(group) or nil
        if group then
            local ok, id = Call(C_SpecializationInfo.GetCombatConfigIDForSpecGroup, group)
            id = ok and Num(id) or nil
            if id and id > 0 then candidates[#candidates + 1] = { id, "specGroup" .. group } end
        end
    end
    local lastReason = "no_config_id"
    for _, candidate in ipairs(candidates) do
        local treeID, reason = ValidateConfig(candidate[1])
        if treeID then return candidate[1], treeID, candidate[2] end
        lastReason = reason
    end
    return nil, nil, lastReason
end

-- true / false / nil. A missing API or an unreadable answer is nil.
function Gate.HasStagedChanges(configID)
    if not (C_Traits and C_Traits.ConfigHasStagedChanges) then return nil end
    return Bool(C_Traits.ConfigHasStagedChanges, configID)
end

function Gate.IsConfigPopulated(configID)
    if not (C_ClassTalents and C_ClassTalents.IsConfigPopulated) then return nil end
    return Bool(C_ClassTalents.IsConfigPopulated, configID)
end

-- Points per tab. Primary source is the call the Camelot tree headers display; the fallback
-- sums activeRank over the tree. Both run only once staged changes are proven absent.
local function SpentFromCurrencyInfos(currencyInfos)
    if IsSecret(currencyInfos) or type(currencyInfos) ~= "table" then return nil end
    local first
    for i = 1, #currencyInfos do
        local info = currencyInfos[i]
        local spent = Num(Field(info, "spent"))
        if i == 1 then first = spent end
        if Num(Field(info, "traitCurrencyID")) == TALENT_CURRENCY_ID then return spent end
    end
    return first
end

function Gate.ReadTabPointsByCurrency(configID, classInfo)
    if not (C_Traits and C_Traits.GetGroupCurrencyInfo) then return nil, { reason = "no_GetGroupCurrencyInfo" } end
    local ok, infos = Call(C_Traits.GetGroupCurrencyInfo, configID, classInfo.order)
    if not ok or IsSecret(infos) or type(infos) ~= "table" then return nil, { reason = "group_currency_unreadable" } end
    local points = {}
    for i = 1, #infos do
        local groupID = Num(Field(infos[i], "traitNodeGroupID"))
        if groupID and classInfo.names[groupID] then
            points[groupID] = SpentFromCurrencyInfos(Field(infos[i], "currencyInfos"))
        end
    end
    for _, tabID in ipairs(classInfo.order) do
        if points[tabID] == nil then return nil, { reason = "tab_missing_" .. tabID } end
    end
    return points, { source = "groupCurrency", unreadable = 0 }
end

function Gate.ReadTabPointsByNodes(configID, treeID, classInfo)
    if not (C_Traits and C_Traits.GetTreeNodes and C_Traits.GetNodeInfo) then
        return nil, { reason = "no_node_api" }
    end
    local ok, nodeIDs = Call(C_Traits.GetTreeNodes, treeID)
    if not ok or IsSecret(nodeIDs) or type(nodeIDs) ~= "table" or #nodeIDs == 0 then
        return nil, { reason = "tree_nodes_unreadable" }
    end
    local points, unreadable, counted = {}, 0, 0
    for _, tabID in ipairs(classInfo.order) do points[tabID] = 0 end
    for _, nodeID in ipairs(nodeIDs) do
        local okNode, node = Call(C_Traits.GetNodeInfo, configID, nodeID)
        local id = okNode and Num(Field(node, "ID")) or nil
        local rank = okNode and Num(Field(node, "activeRank")) or nil
        local groupIDs = okNode and Field(node, "groupIDs") or nil
        -- The client answers a moved or foreign node with an empty struct, not an error.
        if id ~= nodeID or rank == nil or type(groupIDs) ~= "table" then
            unreadable = unreadable + 1
        elseif rank > 0 then
            for _, groupID in ipairs(groupIDs) do
                groupID = Num(groupID)
                if groupID and points[groupID] then
                    points[groupID] = points[groupID] + rank
                    counted = counted + 1
                end
            end
        end
    end
    return points, { source = "nodeSum", unreadable = unreadable, counted = counted }
end

function Gate.ReadTabPoints(configID, treeID, classInfo)
    local points, meta = Gate.ReadTabPointsByCurrency(configID, classInfo)
    if points then return points, meta end
    return Gate.ReadTabPointsByNodes(configID, treeID, classInfo)
end

-- Unspent points tell "nothing spent" apart from "not loaded yet".
local function ReadUnspent(configID, treeID)
    if not (C_Traits and C_Traits.GetTreeCurrencyInfo) then return nil end
    local ok, infos = Call(C_Traits.GetTreeCurrencyInfo, configID, treeID, true)
    if not ok or IsSecret(infos) or type(infos) ~= "table" then return nil end
    for i = 1, #infos do
        if Num(Field(infos[i], "traitCurrencyID")) == TALENT_CURRENCY_ID or #infos == 1 then
            return Num(Field(infos[i], "quantity"))
        end
    end
    return nil
end

-- Pure decision, testable without a client.
-- Returns { isTank = true|false|nil, mainTabID, tiedTabs, topTabs, reason, points }.
function Gate.Decide(points, meta, classInfo, level, unspent)
    local result = { points = points, source = meta and meta.source }
    if points == nil then
        result.reason = meta and meta.reason or "points_unreadable"
        return result
    end

    local ranked = {}
    for index, tabID in ipairs(classInfo.order) do
        ranked[#ranked + 1] = { tabID = tabID, n = points[tabID] or 0, index = index }
    end
    table.sort(ranked, function(a, b)
        if a.n ~= b.n then return a.n > b.n end
        return a.index < b.index
    end)
    local top, second = ranked[1].n, ranked[2].n

    if top == 0 then
        if level and level < FIRST_TALENT_LEVEL then
            result.isTank, result.reason = false, "below_talent_level"
        elseif unspent and unspent > 0 then
            result.isTank, result.reason = false, "no_points_spent"
        else
            result.reason = "not_loaded"
        end
        return result
    end

    -- Each unreadable node in the fallback could hide up to MAX_RANKS_PER_NODE points.
    local unreadable = meta and meta.unreadable or 0
    if unreadable > 0 and (top - second) <= unreadable * MAX_RANKS_PER_NODE then
        result.reason = "partial_read"
        return result
    end

    local tied, topTabs, anyTank, anyOther = {}, {}, false, false
    for _, entry in ipairs(ranked) do
        if entry.n == top then
            tied[#tied + 1] = entry.tabID
            topTabs[entry.tabID] = true
            if classInfo.tank[entry.tabID] then anyTank = true else anyOther = true end
        end
    end
    result.tiedTabs, result.topTabs = tied, topTabs

    if #tied == 1 then
        result.mainTabID = tied[1]
        result.isTank = classInfo.tank[tied[1]] == true
        result.reason = result.isTank and "main_tree_tank" or "main_tree_not_tank"
    elseif anyTank and not anyOther then
        result.isTank, result.reason = true, "tie_all_tank"
    elseif anyOther and not anyTank then
        result.isTank, result.reason = false, "tie_no_tank"
    else
        result.isTank, result.reason = Gate.TIE_MIXED_IS_TANK, "tie_mixed"
    end
    return result
end

function Gate.Evaluate()
    local class = PlayerClass()
    if class == nil then return { reason = "class_unreadable" } end
    local classInfo = Gate.CLASSES[class]
    if classInfo == nil then return { isTank = false, reason = "class_cannot_tank" } end

    local level = PlayerLevel()
    if level and level < FIRST_TALENT_LEVEL then
        return { isTank = false, reason = "below_talent_level" }
    end

    local configID, treeID, source = Gate.GetActiveConfigID()
    if configID == nil then return { reason = source or "no_config_id" } end
    if treeID ~= classInfo.treeID then
        -- Tab IDs are build data; a different tree means they must be re-derived.
        return { reason = "tree_mismatch_" .. tostring(treeID), configID = configID }
    end
    if Gate.IsConfigPopulated(configID) == false then
        return { reason = "not_loaded", configID = configID }
    end
    -- Neither point source is proven committed-only while ranks are staged.
    local staged = Gate.HasStagedChanges(configID)
    if staged == true then return { reason = "staged_changes", configID = configID } end
    if staged == nil then return { reason = "staged_unreadable", configID = configID } end

    local points, meta = Gate.ReadTabPoints(configID, treeID, classInfo)
    local result = Gate.Decide(points, meta, classInfo, level, ReadUnspent(configID, treeID))
    result.configID, result.configSource = configID, source
    return result
end

-- Is one talent node committed? true | false | nil.
-- entryIDsWithCommittedRanks is committed-only. activeRank is used only when that field is
-- absent and staged changes are proven absent, because it may include staged ranks.
function Gate.NodeTaken(nodeID, entryID)
    if not (C_Traits and C_Traits.GetNodeInfo) then return nil end
    local configID = Gate.GetActiveConfigID()
    if configID == nil then return nil end
    local ok, node = Call(C_Traits.GetNodeInfo, configID, nodeID)
    if not ok or node == nil then return nil end
    if Num(Field(node, "ID")) ~= nodeID then return nil end

    local readable, committed = RawField(node, "entryIDsWithCommittedRanks")
    if not readable then return nil end
    if committed ~= nil then
        if type(committed) ~= "table" then return nil end
        local okLen, count = pcall(function() return #committed end)
        if not okLen or Num(count) == nil then return nil end
        local sawUnreadable = false
        for i = 1, count do
            local id = Num(Field(committed, i))
            if id == nil then
                sawUnreadable = true
            elseif entryID == nil or id == entryID then
                return true
            end
        end
        if sawUnreadable then return nil end
        return false
    end

    if Gate.HasStagedChanges(configID) ~= false then return nil end
    local rank = Num(Field(node, "activeRank"))
    if rank == nil or rank < 0 then return nil end
    if rank == 0 then return false end
    if entryID then
        local activeID = Num(Field(Field(node, "activeEntry"), "entryID"))
        if activeID == nil then return nil end
        return activeID == entryID
    end
    return true
end

local spellsReady = false

function Gate.SpellsReady() return spellsReady end

local function SpellKnown(spellID)
    if C_SpellBook and C_SpellBook.IsSpellKnownOrInSpellBook then
        local bank = Enum and Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player
        local known = Bool(C_SpellBook.IsSpellKnownOrInSpellBook, spellID, bank, true)
        if known ~= nil then return known end
    end
    if C_SpellBook and C_SpellBook.IsSpellKnown then
        local known = Bool(C_SpellBook.IsSpellKnown, spellID)
        if known ~= nil then return known end
    end
    return nil
end
Gate.SpellKnown = SpellKnown

-- A spellbook "false" counts only after the first SPELLS_CHANGED; an unloaded book is not evidence.
function Gate.AnySpellKnown(rankSpellIDs)
    local sawFalse, sawUnknown = false, false
    for _, spellID in ipairs(rankSpellIDs or {}) do
        local known = SpellKnown(spellID)
        if known == true then return true end
        if known == false then sawFalse = true else sawUnknown = true end
    end
    if sawFalse and not sawUnknown and spellsReady then return false end
    return nil
end

function Gate.IsTalentTaken(nodeID, entryID, rankSpellIDs)
    local taken = Gate.NodeTaken(nodeID, entryID)
    if taken ~= nil then return taken, "node" end
    if rankSpellIDs then
        local known = Gate.AnySpellKnown(rankSpellIDs)
        if known ~= nil then return known, "spell" end
    end
    return nil, "unknown"
end

-- Watched talents are re-read on gate events only, so Evaluate reads a cached value.
-- The cache is keyed by node and entry; absent until the first readable answer.
local watched, watchedKeys = {}, {}
Gate.talents = {}

local function TalentKey(nodeID, entryID)
    return tostring(nodeID) .. ":" .. tostring(entryID)
end

function Gate.WatchTalent(class, nodeID, entryID, rankSpellIDs)
    local key = TalentKey(nodeID, entryID)
    if watchedKeys[class .. "/" .. key] then return end
    watchedKeys[class .. "/" .. key] = true
    watched[#watched + 1] = { class = class, nodeID = nodeID, entryID = entryID, ranks = rankSpellIDs, key = key }
end

function Gate.TalentTaken(nodeID, entryID)
    return Gate.talents[TalentKey(nodeID, entryID)]
end

local function RefreshTalents(class)
    local changed = false
    for _, watch in ipairs(watched) do
        if watch.class == class then
            local taken = Gate.IsTalentTaken(watch.nodeID, watch.entryID, watch.ranks)
            if taken ~= nil and Gate.talents[watch.key] ~= taken then
                Gate.talents[watch.key] = taken
                changed = true
            end
        end
    end
    return changed
end

Gate.state = { reason = "not_evaluated" }   -- latest read, possibly UNKNOWN
Gate.lastKnown = nil                        -- latest read with isTank ~= nil
local listeners = {}
local retryOutOfCombat = false

function Gate.IsTank() return Gate.lastKnown and Gate.lastKnown.isTank end
function Gate.MainTabID() return Gate.lastKnown and Gate.lastKnown.mainTabID end
function Gate.TopTabs() return Gate.lastKnown and Gate.lastKnown.topTabs end
function Gate.TabPoints() return Gate.lastKnown and Gate.lastKnown.points end
function Gate.RegisterCallback(fn) listeners[#listeners + 1] = fn end

-- One listener must not break the gate, but its error still has to reach BugSack.
local function Notify(previous)
    for _, fn in ipairs(listeners) do
        local ok, err = pcall(fn, Gate.lastKnown, previous)
        if not ok then
            local handler = geterrorhandler and geterrorhandler()
            if handler then pcall(handler, "Nem: Tank Alerts [ForeverGate]: " .. tostring(err)) end
        end
    end
end

local function TiedSignature(result)
    local tied = result and result.tiedTabs
    if type(tied) ~= "table" then return "" end
    local ids = {}
    for i = 1, #tied do ids[i] = tied[i] end
    table.sort(ids)
    return table.concat(ids, ",")
end

local function Changed(a, b)
    if a == nil or b == nil then return a ~= b end
    return a.isTank ~= b.isTank or a.mainTabID ~= b.mainTabID or TiedSignature(a) ~= TiedSignature(b)
end

function Gate.Refresh(event)
    local previous = Gate.lastKnown
    local okEval, result = pcall(Gate.Evaluate)
    if not okEval or type(result) ~= "table" then result = { reason = "evaluate_error" } end
    result.event = event
    Gate.state = result
    local talentsChanged = RefreshTalents(PlayerClass())
    if result.isTank == nil then
        local okCombat, inCombat = Call(InCombatLockdown)
        retryOutOfCombat = okCombat and inCombat == true
    else
        retryOutOfCombat = false
        Gate.lastKnown = result
    end
    if talentsChanged or Changed(previous, Gate.lastKnown) then Notify(previous) end
    return result
end

Gate.EVENTS = {
    "PLAYER_LOGIN", "PLAYER_ENTERING_WORLD",
    "TRAIT_CONFIG_LIST_UPDATED", "TRAIT_CONFIG_CREATED", "TRAIT_CONFIG_UPDATED", "TRAIT_NODE_CHANGED",
    "CONFIG_COMMIT_FAILED", "ACTIVE_COMBAT_CONFIG_CHANGED", "ACTIVE_TALENT_GROUP_CHANGED",
    "PLAYER_TALENT_UPDATE", "TALENTS_INVOLUNTARILY_RESET", "PLAYER_LEVEL_UP",
    "SPELLS_CHANGED", "LEARNED_SPELL_IN_SKILL_LINE", "PLAYER_REGEN_ENABLED",
}

function Gate.OnEvent(_, event, arg1)
    if event == "SPELLS_CHANGED" then
        -- Fires on every shapeshift. Only the first one adds evidence (the spellbook is loaded).
        local first = not spellsReady
        spellsReady = true
        if not first and Gate.lastKnown ~= nil then return end
    elseif event == "PLAYER_REGEN_ENABLED" then
        if not retryOutOfCombat then return end
    elseif event == "TRAIT_CONFIG_UPDATED" then
        local active = Gate.GetActiveConfigID()
        if active ~= nil and Num(arg1) ~= nil and arg1 ~= active then return end  -- a saved loadout
    elseif event == "PLAYER_LEVEL_UP" then
        levelOverride = Num(arg1)   -- UnitLevel can still report the old level during this event
    end
    Gate.Refresh(event)
    levelOverride = nil
end

if type(CreateFrame) == "function" then
    local frame = CreateFrame("Frame")
    for _, event in ipairs(Gate.EVENTS) do pcall(frame.RegisterEvent, frame, event) end
    pcall(frame.RegisterUnitEvent, frame, "PLAYER_SPECIALIZATION_CHANGED", "player")
    frame:SetScript("OnEvent", Gate.OnEvent)
    Gate.frame = frame
end

-- Diagnostic: both point sources side by side.
function Gate.Diagnose()
    local class = PlayerClass()
    local classInfo = class and Gate.CLASSES[class]
    local configID, treeID, source = Gate.GetActiveConfigID()
    local out = { class = class, configID = configID, treeID = treeID, configSource = source }
    if classInfo and configID then
        out.byCurrency, out.currencyMeta = Gate.ReadTabPointsByCurrency(configID, classInfo)
        out.byNodes, out.nodeMeta = Gate.ReadTabPointsByNodes(configID, treeID, classInfo)
        out.staged = Gate.HasStagedChanges(configID)
        out.populated = Gate.IsConfigPopulated(configID)
        out.unspent = ReadUnspent(configID, treeID)
    end
    out.decision = Gate.Evaluate()
    return out
end

return Gate
