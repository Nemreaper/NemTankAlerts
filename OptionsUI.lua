-- Nem: Tank Alerts — Options UI Panel
-- Isolated /nta configuration workspace. Loaded after NemTankAlerts.lua so core
-- combat evaluation, profile storage, and voice coordination never depend on UI code.

local _, ns = ...
local L = ns.L
local UI = ns.UI
local CR = ns.ClientRead
local PS = ns.ProfileStore
local VC = ns.VoiceCoordinator
local NTA = ns.NTA
local internal = ns.internal

local ipairs, pairs = ipairs, pairs
local math_floor, math_max = math.floor, math.max
local string_format, string_lower = string.format, string.lower
local table_sort = table.sort
local type, tostring, pcall = type, tostring, pcall

local PlainNumber = CR.PlainNumber
local PlainString = CR.PlainString
local Clamp = CR.Clamp

local CORE_DEFAULTS = PS.CORE_DEFAULTS
local DEFAULT_FONT_NAME = PS.DEFAULT_FONT_NAME
local ClampAlertOffset = PS.ClampAlertOffset
local TruncateUTF8 = PS.TruncateUTF8

local CancelAudioWake = VC.CancelAudioWake

local NTA_VERSION = internal.NTA_VERSION
local NTA_MEDIA = internal.NTA_MEDIA
local state = internal.state
local BUNDLED_FONTS = internal.BUNDLED_FONTS
local BUNDLED_SOUNDS = internal.BUNDLED_SOUNDS
local FONT_NAMES = internal.FONT_NAMES
local LSM = internal.LSM
local Msg = internal.Msg
local RefreshFontNames = internal.RefreshFontNames
local ResolveFontPath = internal.ResolveFontPath
local ResolveUIFont = internal.ResolveUIFont
local GetClassTheme = internal.GetClassTheme
local AlertDisplaySpellID = internal.AlertDisplaySpellID
local GetAlertLabel = internal.GetAlertLabel
local GetAlertDefaultText = internal.GetAlertDefaultText
local GetAlertText = internal.GetAlertText
local AlertOwnsSound = internal.AlertOwnsSound
local AlertPlaybackSound = internal.AlertPlaybackSound
local IsTTSSound = internal.IsTTSSound
local SoundDisplayName = internal.SoundDisplayName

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
        version         = NTA_VERSION,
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
    local previewAlertKey = nil
    local function PlayPreviewCue(focusedKey)
        local module = state.activeModule
        if not module or not module.alerts then return end
        local targetAlert
        local lookupKey = focusedKey or previewAlertKey
        if lookupKey then
            for _, alert in ipairs(module.alerts) do
                if alert.key == lookupKey then targetAlert = alert; break end
            end
        end
        if not targetAlert then
            for _, alert in ipairs(module.alerts) do
                if NTA:GetAlertConfig(module, alert).enabled ~= false and internal.IsAlertKnownOOC(alert) ~= false then
                    targetAlert = alert; break
                end
            end
        end
        if not targetAlert then
            for _, alert in ipairs(module.alerts) do
                if NTA:GetAlertConfig(module, alert).enabled ~= false then targetAlert = alert; break end
            end
            targetAlert = targetAlert or module.alerts[1]
        end
        if targetAlert then
            local cfg = NTA:GetAlertConfig(module, targetAlert)
            local selected = AlertPlaybackSound(targetAlert, cfg.soundName,
                state.resolvedSpellIDs[targetAlert.storageID])
            NTA:PreviewSound(selected, targetAlert.priority)
        end
    end

    local preview = panel:CreateHudPreview({
        height               = 96,
        collapseText         = L["Collapse"],
        expandText           = L["Expand"],
        steadyText           = L["Steady Inspect"],
        resumeText           = L["Resume Pulse"],
        cueText              = L["Play Cue"],
        defaultCollapsedTabs = { [3] = true, [4] = true },
        onPlayCue            = PlayPreviewCue,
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

    local function UpdatePreview()
        if not preview then return end
        local db = NTA.db or CORE_DEFAULTS
        local module = state.activeModule
        local previewLines = {}
        local focusedKey, focusedLabel = nil, nil
        if module and module.alerts then
            if previewAlertKey then
                for _, alert in ipairs(module.alerts) do
                    if alert.key == previewAlertKey then
                        local cfg = NTA:GetAlertConfig(module, alert)
                        local col = cfg.color or alert.defaultColor or { r = 1, g = 1, b = 1 }
                        previewLines[1] = {
                            text     = GetAlertText(module, alert, state.resolvedSpellIDs[alert.storageID]),
                            color    = col,
                            priority = alert.priority or NTA.VOICE_PRIO_NORMAL,
                        }
                        focusedKey = alert.key
                        focusedLabel = GetAlertLabel(module, alert)
                        break
                    end
                end
            end
            if #previewLines == 0 then
                local limit = db.singleAlertMode and 1 or 3
                local knownBucket, unknownBucket, untalentedBucket = {}, {}, {}
                for _, alert in ipairs(module.alerts) do
                    local cfg = NTA:GetAlertConfig(module, alert)
                    if cfg.enabled ~= false then
                        local k = internal.IsAlertKnownOOC(alert)
                        if k == true then
                            knownBucket[#knownBucket + 1] = alert
                        elseif k == false then
                            untalentedBucket[#untalentedBucket + 1] = alert
                        else
                            unknownBucket[#unknownBucket + 1] = alert
                        end
                    end
                end
                local ordered = {}
                for _, a in ipairs(knownBucket) do ordered[#ordered + 1] = a end
                for _, a in ipairs(unknownBucket) do ordered[#ordered + 1] = a end
                for _, a in ipairs(untalentedBucket) do ordered[#ordered + 1] = a end
                for _, alert in ipairs(ordered) do
                    local cfg = NTA:GetAlertConfig(module, alert)
                    local col = cfg.color or alert.defaultColor or { r = 1, g = 1, b = 1 }
                    previewLines[#previewLines + 1] = {
                        text     = GetAlertText(module, alert, state.resolvedSpellIDs[alert.storageID]),
                        color    = col,
                        priority = alert.priority or NTA.VOICE_PRIO_NORMAL,
                    }
                    if not focusedKey then focusedKey = alert.key end
                    if #previewLines >= limit then break end
                end
            end
        end
        if preview.SetFocusedRow then
            preview:SetFocusedRow(focusedKey, focusedLabel or "")
        end
        local fontSizeVal = math_floor(Clamp(db.fontSize, 1, 100, 25) + 0.5)
        local yVal = PlainNumber(db.y) or CORE_DEFAULTS.y
        local xVal = PlainNumber(db.x) or CORE_DEFAULTS.x
        local hasFocus = type(focusedLabel) == "string" and focusedLabel ~= ""
        local summaryText = hasFocus
            and string_format("%s · %dpx · %s · %s",
                db.fontName or DEFAULT_FONT_NAME,
                fontSizeVal, OutlineText(), FlashText())
            or string_format("%s · %s · %dpx · %s · %s",
                L["Live HUD"], db.fontName or DEFAULT_FONT_NAME,
                fontSizeVal, OutlineText(), FlashText())
        preview:Update({
            fontPath   = ResolveFontPath(db.fontName),
            fontSize   = fontSizeVal,
            fontFlags  = db.fontOutline or "OUTLINE",
            flash      = db.flash ~= false,
            flashStyle = db.flashStyle or "pulse",
            unlocked   = NTA.frameUnlocked == true,
            summary    = summaryText,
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
        internal.ResetSingleAlertOwner()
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
    local function WhiteRowLabel(parent, text, y, maxWidth)
        local fs = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        fs:SetPoint("TOPLEFT", parent, "TOPLEFT", 2, y)
        fs:SetJustifyH("LEFT")
        if maxWidth then
            fs:SetWidth(maxWidth)
            fs:SetWordWrap(false)
        end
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

    -- Behavior & Localization card (Single Alert Mode lives strictly in sidebar)
    local behCard = panel:Card(dispContent, {
        title    = L["Behavior & Localization"],
        maxWidth = 560,
    })
    behCard:SetPoint("TOPLEFT", typoCard, "BOTTOMLEFT", 0, -10)

    local bb = behCard.body
    WhiteRowLabel(bb, L["Language"], -6, 144)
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

    local BEH_TOGGLE_X = 376
    WhiteRowLabel(bb, L["Disable in Town / Rest Areas"], -39, BEH_TOGGLE_X - 16)
    local swDisableTown = panel:ToggleSwitch(bb, {
        get = function() return NTA.db.disableInTown == true end,
        set = function(value)
            NTA.db.disableInTown = value and true or false
            NTA:EvaluateCurrentSpec("context")
        end,
    })
    swDisableTown:SetPoint("TOPLEFT", bb, "TOPLEFT", BEH_TOGGLE_X, -38)
    local behH = behCard:FitHeight(64)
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
    local AUD_DD_X = 180
    local AUD_TOGGLE_X = 360
    WhiteRowLabel(ab, L["Enable Voice Alerts"], -5, AUD_TOGGLE_X - 16)
    local swVoice = panel:ToggleSwitch(ab, {
        get = function() return NTA.db.voiceEnabled end,
        set = function(value) NTA.db.voiceEnabled = value and true or false end,
    })
    swVoice:SetPoint("TOPLEFT", ab, "TOPLEFT", AUD_TOGGLE_X, -5)

    local channels = {
        { text = L["Master"],   value = "Master" },
        { text = L["Music"],    value = "Music" },
        { text = L["Effects"],  value = "SFX" },
        { text = L["Ambience"], value = "Ambience" },
        { text = L["Dialog"],   value = "Dialog" },
    }
    WhiteRowLabel(ab, L["Output Channel"], -37, AUD_DD_X - 12)
    local channelDD = panel:FlatDropdown(ab, {
        width  = 220,
        height = 24,
        items  = channels,
        get    = function() return NTA.db.soundChannel or "Master" end,
        set    = function(value) NTA.db.soundChannel = value end,
    })
    channelDD:SetPoint("TOPLEFT", ab, "TOPLEFT", AUD_DD_X, -33)
    WhiteRowLabel(ab, L["Mute Already-Ready Spells on Pull"], -69, AUD_TOGGLE_X - 16)
    local swPullMute = panel:ToggleSwitch(ab, {
        get = function() return NTA.db.muteReadyOnPull ~= false end,
        set = function(value) NTA.db.muteReadyOnPull = value and true or false end,
    })
    swPullMute:SetPoint("TOPLEFT", ab, "TOPLEFT", AUD_TOGGLE_X, -69)
    WhiteRowLabel(ab, L["Mute Voice in Solo World"], -101, AUD_TOGGLE_X - 16)
    local swMuteSolo = panel:ToggleSwitch(ab, {
        get = function() return NTA.db.muteVoiceInSoloWorld == true end,
        set = function(value) NTA.db.muteVoiceInSoloWorld = value and true or false end,
    })
    swMuteSolo:SetPoint("TOPLEFT", ab, "TOPLEFT", AUD_TOGGLE_X, -101)
    local audH = audCard:FitHeight(124)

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
    -- Unsupported-Spec Gate (SW3 shared gate with dynamic Forever/Retail copy)
    -- ============================================================
    local function UnsupportedGateReason()
        local adapter = NTA:GetFlavorAdapter()
        if adapter and type(adapter.UnsupportedSpecReason) == "function" then
            local reason = adapter.UnsupportedSpecReason()
            if type(reason) == "string" and reason ~= "" then return reason end
        end
        return L["Only Blood, Vengeance, Guardian, Brewmaster, and Protection tank specializations are supported."]
    end

    local gateCtrl = panel:CreateUnsupportedGate({
        title       = L["Spec Not Supported"],
        emblemFrame = NTA_MEDIA .. "emblem-frame",
        emblemMark  = NTA_MEDIA .. "emblem-mark",
        getReason   = UnsupportedGateReason,
    })

    local function ShowGate()
        if preview then preview.frame:Hide() end
        panel.body:Hide()
        panel.footerBar:Hide()
        panel:SetSpecBadge(nil)
        gateCtrl:Show()
    end
    local function HideGate()
        gateCtrl:Hide()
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

            -- M3: Out-of-combat Loadout Awareness pill ("Active" / "Untalented"; hidden on nil/UNKNOWN)
            local statusChip = panel:PriorityChip(line1, {
                width  = 52,
                tag    = L["Active"],
                bg     = { 0.16, 0.78, 0.45, 0.14 },
                color  = { 0.48, 0.94, 0.68 },
                border = { 0.16, 0.78, 0.45, 0.42 },
            })
            statusChip:SetPoint("LEFT", prioBox, "RIGHT", 4, 0)
            statusChip:Hide()

            local loadoutKnown = nil
            local function SyncLoadoutStatus()
                loadoutKnown = internal.IsAlertKnownOOC(alert)
                if loadoutKnown == true then
                    statusChip.label:SetText(L["Active"])
                    statusChip.label:SetTextColor(0.48, 0.94, 0.68, 1)
                    if statusChip.SetBackdropColor then statusChip:SetBackdropColor(0.16, 0.78, 0.45, 0.14) end
                    if statusChip.SetBackdropBorderColor then statusChip:SetBackdropBorderColor(0.16, 0.78, 0.45, 0.42) end
                    local tw = statusChip.label.GetStringWidth and statusChip.label:GetStringWidth() or 34
                    statusChip:SetWidth(math_max(44, math_floor(tw + 14 + 0.5)))
                    statusChip:Show()
                elseif loadoutKnown == false then
                    statusChip.label:SetText(L["Untalented"])
                    statusChip.label:SetTextColor(0.76, 0.80, 0.88, 1)
                    if statusChip.SetBackdropColor then statusChip:SetBackdropColor(0.46, 0.52, 0.62, 0.16) end
                    if statusChip.SetBackdropBorderColor then statusChip:SetBackdropBorderColor(0.54, 0.60, 0.70, 0.42) end
                    local tw = statusChip.label.GetStringWidth and statusChip.label:GetStringWidth() or 58
                    statusChip:SetWidth(math_max(64, math_floor(tw + 14 + 0.5)))
                    statusChip:Show()
                else
                    statusChip:Hide()
                end
            end
            SyncLoadoutStatus()

            -- M3: Live spell tooltip over alert label / status pill (clicking focuses Live HUD Preview)
            local lblHit = CreateFrame("Frame", nil, line1)
            lblHit:SetPoint("TOPLEFT", lbl, "TOPLEFT", -2, 4)
            lblHit:SetPoint("BOTTOMRIGHT", statusChip, "BOTTOMRIGHT", 2, -3)
            lblHit:EnableMouse(true)
            lblHit:SetScript("OnEnter", function(s)
                rowHovered = true
                PaintRowPreview()
                if GameTooltip and GameTooltip.SetOwner then
                    GameTooltip:SetOwner(s, "ANCHOR_RIGHT")
                    local sid = AlertDisplaySpellID(alert)
                    if sid and GameTooltip.SetSpellByID then
                        pcall(GameTooltip.SetSpellByID, GameTooltip, sid)
                    else
                        GameTooltip:SetText(GetAlertLabel(module, alert), 1, 1, 1)
                    end
                    if loadoutKnown == false then
                        GameTooltip:AddLine(
                            L["Not in your current talent build — will activate automatically if talented"],
                            0.76, 0.80, 0.88, true)
                    end
                    GameTooltip:Show()
                end
            end)
            lblHit:SetScript("OnLeave", function()
                rowHovered = false
                PaintRowPreview()
                if GameTooltip and GameTooltip.Hide then GameTooltip:Hide() end
            end)
            lblHit:SetScript("OnMouseUp", function(_, button)
                if button and button ~= "LeftButton" then return end
                if previewAlertKey == alertKey then
                    previewAlertKey = nil
                else
                    previewAlertKey = alertKey
                end
                RefreshPreviewRowSelection()
                UpdatePreview()
            end)

            -- Right side of Line 1 (anchored right-to-left)
            local playBtn = panel:FlatButton(line1, {
                icon     = "play-triangle",
                iconSize = 10,
                width    = 24,
                height   = 24,
                tooltip  = L["Play voice cue"],
                onClick  = function()
                    previewAlertKey = alertKey
                    RefreshPreviewRowSelection()
                    UpdatePreview()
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
            local rightAnchor = line2
            local rightAnchorPoint = "RIGHT"
            local rightAnchorGap = 0
            local bufDD
            if alert.kind == "power" and alert.belowMax ~= nil then
                bufDD = panel:FlatDropdown(line2, {
                    width = 48, height = 20, menuWidth = 56,
                    items = {
                        { text = "0", value = 0 },
                        { text = "1", value = 1 },
                    },
                    get = function()
                        local v = PlainNumber(Config().belowMax)
                        return v ~= nil and v or alert.belowMax
                    end,
                    set = function(value)
                        Config().belowMax = (value == 0) and 0 or 1
                        NTA:EvaluateCurrentSpec("option")
                    end,
                })
                bufDD:SetPoint("RIGHT", line2, "RIGHT", 0, 0)
                local bufLbl = line2:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
                bufLbl:SetPoint("RIGHT", bufDD, "LEFT", -6, 0)
                bufLbl:SetText(L["Cap Buffer:"])
                bufLbl:SetTextColor(PAL.TEXT_SECONDARY[1], PAL.TEXT_SECONDARY[2], PAL.TEXT_SECONDARY[3], 1)
                panel:Reface(bufLbl, 10, "")
                rightAnchor = bufLbl
                rightAnchorPoint = "LEFT"
                rightAnchorGap = -8
            end
            resetBtn:SetPoint("RIGHT", rightAnchor, rightAnchorPoint, rightAnchorGap, 0)
            resetBtn:Hide()

            local initCol = GetAlertColor()
            eb = panel:FlatEditBox(line2, {
                height     = 20,
                maxLetters = 120,
                textColor  = { initCol.r, initCol.g, initCol.b },
            })
            eb:SetPoint("LEFT", txtLbl, "RIGHT", 6, 0)
            eb:SetPoint("RIGHT", rightAnchor, rightAnchorPoint, rightAnchorGap, 0)

            local function SyncResetButton()
                local saved = Config().text
                local hasCustom = (saved ~= nil and saved ~= "")
                resetBtn:SetShown(hasCustom)
                eb:ClearAllPoints()
                eb:SetPoint("LEFT", txtLbl, "RIGHT", 6, 0)
                if hasCustom then
                    eb:SetPoint("RIGHT", resetBtn, "LEFT", -6, 0)
                else
                    eb:SetPoint("RIGHT", rightAnchor, rightAnchorPoint, rightAnchorGap, 0)
                end
            end

            local function RefreshTextBox()
                local curCol = GetAlertColor()
                colorBar:SetColorTexture(curCol.r, curCol.g, curCol.b, 1)
                eb:SetTextColorOverride(curCol.r, curCol.g, curCol.b)
                eb:SetText(GetAlertText(module, alert))
                eb:SetCursorPosition(0)
                if bufDD and bufDD.Refresh then bufDD:Refresh() end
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
                card         = card,
                line2        = line2,
                alert        = alert,
                label        = lbl,
                statusChip   = statusChip,
                labelHit     = lblHit,
                editBox      = eb,
                offsetBox    = yb,
                resetBtn     = resetBtn,
                paintPreview = PaintRowPreview,
                refresh      = function()
                    lbl:SetText(GetAlertLabel(module, alert))
                    SyncLoadoutStatus()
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
        swPullMute:Refresh()
        swDisableTown:Refresh()
        swMuteSolo:Refresh()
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
    local inCombat = internal.ReadCombatState()
    if inCombat ~= false then Msg(L["Can't open options during combat."]); return end
    local panel = self:BuildOptionsPanel()
    if panel then
        self._panelWasOpen = true
        panel:Open()
    end
end
