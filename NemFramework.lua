local ADDON_NAME, ns = ...
ns.UI = ns.UI or {}
local UI = ns.UI

local CreateFrame       = CreateFrame
local CreateColor       = CreateColor
local math_ceil         = math.ceil
local math_floor        = math.floor
local math_max          = math.max
local math_min          = math.min
local string_upper      = string.upper
local GetCursorPosition = GetCursorPosition

UI.V_SPACING = 16
UI.H_SPACING = 20

-- Dynamic media resolution so NemFramework.lua stays 100% byte-identical across all 5 Nem addons
local MEDIA_PREFIX = (type(ADDON_NAME) == "string" and ADDON_NAME ~= "")
    and ("Interface\\AddOns\\" .. ADDON_NAME .. "\\Media\\")
    or "Interface\\AddOns\\NemPetAlerts\\Media\\"
local KIT_TEXTURE         = MEDIA_PREFIX .. "nem-kit"
local SHADOW_TEXTURE      = MEDIA_PREFIX .. "nem-shadow"
local GRAIN_TEXTURE       = MEDIA_PREFIX .. "nem-grain"
local PLATE_TEXTURE       = MEDIA_PREFIX .. "nem-plate"
local WELL_TEXTURE        = MEDIA_PREFIX .. "nem-well"
local GLOW_TEXTURE        = MEDIA_PREFIX .. "nem-glow"
local SEAT_TEXTURE        = MEDIA_PREFIX .. "nem-seat"
local MILLED_SEAM_TEXTURE = MEDIA_PREFIX .. "nem-milled-seam"
local LATTICE_TEXTURE     = MEDIA_PREFIX .. "nem-lattice"
local MATTE_TEXTURE       = MEDIA_PREFIX .. "nem-matte"
local HEADER_HEX_TEXTURE   = MEDIA_PREFIX .. "nem-header-hex"
local HEX_DOT_TEXTURE      = MEDIA_PREFIX .. "nem-hex-dot"
local EMBLEM_FRAME_TEXTURE = MEDIA_PREFIX .. "emblem-frame"
local EMBLEM_MARK_TEXTURE  = MEDIA_PREFIX .. "emblem-mark"
local BAYGLOW_TEXTURE      = MEDIA_PREFIX .. "nem-bayglow"
local WATERMARK_TEXTURE    = MEDIA_PREFIX .. "emblem-watermark"

UI.MEDIA = {
    kit         = KIT_TEXTURE,
    shadow      = SHADOW_TEXTURE,
    grain       = GRAIN_TEXTURE,
    plate       = PLATE_TEXTURE,
    well        = WELL_TEXTURE,
    glow        = GLOW_TEXTURE,
    seat        = SEAT_TEXTURE,
    milledSeam  = MILLED_SEAM_TEXTURE,
    lattice     = LATTICE_TEXTURE,
    matte       = MATTE_TEXTURE,
    headerHex   = HEADER_HEX_TEXTURE,
    hexDot      = HEX_DOT_TEXTURE,
    emblemFrame = EMBLEM_FRAME_TEXTURE,
    emblemMark  = EMBLEM_MARK_TEXTURE,
    bayglow     = BAYGLOW_TEXTURE,
    watermark   = WATERMARK_TEXTURE,
    -- Canonical v3.6/v3.7 uppercase aliases for Wave 2 consumers (/nemsetup, /nemaddons)
    MATTE       = MATTE_TEXTURE,
    HEADER_HEX  = HEADER_HEX_TEXTURE,
    HEX_DOT     = HEX_DOT_TEXTURE,
    BAYGLOW     = BAYGLOW_TEXTURE,
    WATERMARK   = WATERMARK_TEXTURE,
}

-- De-crushed 4-tier cool-slate surface ladder (NemFramework v3.7 E1, shared across the Nem suite)
local PALETTE = {
    BG_WELL        = { 0.024, 0.035, 0.063, 1.00 }, -- S-1/S3 recessed wells, inputs, Live HUD floor (#060910)
    BG_CHROME      = { 0.063, 0.090, 0.141, 1.00 }, -- S0-CNC machined chrome: titlebar & footer (#101724, 1.00 opaque)
    BG_HUD_STRIP   = { 0.027, 0.043, 0.071, 1.00 }, -- Smooth grain-free dark satin Live HUD header strip (#070b12)
    BG_SIDEBAR_TOP = { 0.075, 0.106, 0.169, 1.00 }, -- S0-Rail satin anodized top (#131B2B)
    BG_SIDEBAR_BOT = { 0.043, 0.063, 0.106, 1.00 }, -- S0-Rail satin anodized bottom (#0B101B)
    BG_CANVAS      = { 0.043, 0.063, 0.102, 1.00 }, -- S1 de-crushed recessed matte slate bay top (#0B101A, 1.00 opaque)
    BG_CANVAS_BOT  = { 0.035, 0.051, 0.086, 1.00 }, -- S1 de-crushed recessed matte slate bay bottom (#090D16, 1.00 opaque)
    BG_CARD        = { 0.078, 0.114, 0.180, 1.00 }, -- S2 1.00-opaque machined section cards (#141D2E)
    BG_CARD_HEADER = { 0.102, 0.145, 0.231, 1.00 }, -- S2 machined 28px card header strip top (#1A253B)
    BG_RAISED      = { 0.106, 0.141, 0.208, 1.00 }, -- S3 alert rows, secondary buttons, popovers
    BG_RAISED_HOV  = { 0.137, 0.184, 0.267, 1.00 }, -- S3 hover
    BG_CTA         = { 0.115, 0.152, 0.220, 1.00 }, -- Primary CTA neutral anodized slate body
    BG_CTA_HOV     = { 0.145, 0.192, 0.275, 1.00 }, -- Primary CTA hover
    BORDER_NEUTRAL = { 1.0,   1.0,   1.0,   0.08 }, -- structural dividers, idle outlines
    BORDER_CARD    = { 1.0,   1.0,   1.0,   0.07 }, -- idle card border
    BORDER_INPUT   = { 0.60,  0.72,  0.88,  0.16 }, -- E1 crisp 1px rim for recessed wells & flat inputs
    HIGHLIGHT_TOP  = { 0.70,  0.82,  1.00,  0.20 }, -- E1 1px crisp top inner card specular catchlight
    TEXT_LABEL     = { 1.0,   1.0,   1.0,   1.00 }, -- pure-white primary labels & data values
    TEXT_SECONDARY = { 0.58,  0.64,  0.72,  1.00 }, -- subtitles, column headers, hints
    TEXT_LOCKED    = { 0.58,  0.64,  0.74,  1.00 }, -- R3-8 locked input value text (>= 4.8:1 on #05080f)
    TEXT_MUTED     = { 0.40,  0.45,  0.54,  1.00 }, -- disabled text, placeholders
    TEXT_SLASH     = { 0.54,  0.59,  0.69,  1.00 }, -- R4-6 lifted /slash hint (#8A97AF, >= 4.5:1)
    TEXT_VERSION   = { 0.58,  0.65,  0.76,  1.00 }, -- E3 lifted footer version text over diagonal light echo
    SCROLL_TRACK   = { 0.0,   0.0,   0.0,   0.34 }, -- quiet 6px scrollbar track (R3-4)
    SCROLL_THUMB   = { 0.58,  0.64,  0.72,  0.40 }, -- idle 4px scrollbar thumb lifted to 0.40 (R3-4)
    -- Backward-compatible v2 palette aliases
    BG_ROOT        = { 0.043, 0.063, 0.102, 1.00 },
    BG_MAIN        = { 0.043, 0.063, 0.102, 1.00 },
    BG_ROW         = { 0.106, 0.141, 0.208, 1.00 },
    BG_ROW_ALT     = { 0.094, 0.125, 0.184, 1.00 },
    BG_INPUT       = { 0.024, 0.035, 0.063, 1.00 },
    BG_BTN         = { 0.106, 0.141, 0.208, 1.00 },
    BORDER_SUBTLE  = { 1.0,   1.0,   1.0,   0.08 },
    SCROLL_RAIL    = { 0.0,   0.0,   0.0,   0.34 },
}
UI.PALETTE = PALETTE

-- 4x4 glyph atlas cells inside Media/nem-kit.tga (256x256, 64x64 cells)
local KIT_CELLS = {
    ["chevron-down"]  = { 0, 0 },
    ["chevron-right"] = { 1, 0 },
    ["close-x"]       = { 2, 0 },
    ["check"]         = { 3, 0 },
    ["play-triangle"] = { 0, 1 },
    ["eye"]           = { 1, 1 },
    ["speaker"]       = { 2, 1 },
    ["speaker-muted"] = { 3, 1 },
    ["lock"]          = { 0, 2 },
    ["search"]        = { 1, 2 },
    ["radio-dot"]     = { 2, 2 },
    ["resize-grip"]   = { 3, 2 },
    ["chevron-up"]    = { 0, 3 },
    ["trash-x"]       = { 1, 3 },
    ["spark"]         = { 2, 3 },
    ["shield"]        = { 3, 3 },
}
UI.KIT_CELLS = KIT_CELLS

local FLAT_BACKDROP = {
    bgFile   = "Interface\\Buttons\\WHITE8x8",
    edgeFile = "Interface\\Buttons\\WHITE8x8",
    tile     = false,
    edgeSize = 1,
    insets   = { left = 1, right = 1, top = 1, bottom = 1 },
}

local function Clamp(v, lo, hi)
    if v ~= v then return lo end
    if v < lo then return lo end
    if v > hi then return hi end
    return v
end

-- E2 Class Luminance Normalization Helper (NemFramework v3.7)
local function ClassLuminance(r, g, b)
    r = Clamp(tonumber(r) or 1, 0, 1)
    g = Clamp(tonumber(g) or 1, 0, 1)
    b = Clamp(tonumber(b) or 1, 0, 1)
    return math_max(0.12, 0.2126 * r + 0.7152 * g + 0.0722 * b)
end
UI.ClassLuminance = ClassLuminance

-- Luminance-compensated additive light math + Rogue warm-gold shift (NemFramework v3.5)
function UI.ComputeLightColor(r, g, b)
    r = Clamp(tonumber(r) or 1, 0, 1)
    g = Clamp(tonumber(g) or 1, 0, 1)
    b = Clamp(tonumber(b) or 1, 0, 1)
    local L = 0.2126 * r + 0.7152 * g + 0.0722 * b
    local k = Clamp(0.55 / math_max(L, 0.20), 0.60, 1.60)

    -- Warm-gold shift for very high-luminance yellow (e.g. Rogue #FFF468) so additive bloom never casts chartreuse/khaki
    local lr, lg, lb = r, g, b
    if r > 0.90 and g > 0.85 and b < 0.55 then
        lr = 1.00
        lg = math_max(0.76, g * 0.86)
        lb = math_max(0.24, b * 0.65)
    end
    return lr, lg, lb, k, L
end

-- 13-class titanium-alloy tint for single-layer 2D hex backplate & H1 emblem collar (NemFramework v3.6)
-- 65% cool titanium (0.62, 0.72, 0.88) + 35% warm-compensated class light (lr, lg, lb)
function UI.ComputeAlloyTint(r, g, b)
    local lr, lg, lb, k, L = UI.ComputeLightColor(r, g, b)
    local ar = 0.65 * 0.62 + 0.35 * lr
    local ag = 0.65 * 0.72 + 0.35 * lg
    local ab = 0.65 * 0.88 + 0.35 * lb
    local latticeA   = Clamp(0.105 * k, 0.078, 0.135)
    local headerHexA = Clamp(0.062 * k, 0.042, 0.082)
    return ar, ag, ab, latticeA, headerHexA, k, lr, lg, lb, L
end

-- Luminance-normalized live class-color accent tiers (shared across all 5 addons)
function UI.ComputeAccentTiers(r, g, b)
    r = Clamp(tonumber(r) or 1, 0, 1)
    g = Clamp(tonumber(g) or 1, 0, 1)
    b = Clamp(tonumber(b) or 1, 0, 1)
    local ar, ag, ab, latticeA, headerHexA, k, lr, lg, lb, L = UI.ComputeAlloyTint(r, g, b)
    local Y = ClassLuminance(r, g, b)
    local ySafe = math_max(L, 0.22)
    local strokeAlpha = Clamp(0.36 / ySafe, 0.38, 0.82)
    local fillAlpha   = Clamp(0.12 / ySafe, 0.11, 0.28)
    local glowAlpha   = Clamp(0.11 / ySafe, 0.09, 0.22)

    local tr, tg, tb = r, g, b
    local isPriestWhite = (r >= 0.99 and g >= 0.99 and b >= 0.99)
    if L < 0.45 then
        local lift = math_min(0.42, (0.50 - L) / 0.55)
        tr = r + (1 - r) * lift
        tg = g + (1 - g) * lift
        tb = b + (1 - b) * lift
    elseif L > 0.85 and not isPriestWhite then
        tr = r * 0.88
        tg = g * 0.88
        tb = b * 0.88
    end

    return {
        r = r, g = g, b = b,
        lr = lr, lg = lg, lb = lb,
        ar = ar, ag = ag, ab = ab,
        k = k, L = L, Y = Y,
        strokeAlpha     = strokeAlpha,
        fillAlpha       = fillAlpha,
        glowAlpha       = glowAlpha,
        topLineAlpha    = Clamp(0.55 * k, 0.48, 0.92),
        traceAlpha      = Clamp(0.85 * k, 0.55, 1.00),
        pipeIdleA       = Clamp(0.28 * k, 0.18, 0.42),
        pipeHoverA      = Clamp(0.42 * k, 0.26, 0.56),
        navGlowA        = Clamp(0.18 * k, 0.12, 0.26),
        toggleGlowA     = Clamp(0.26 * k, 0.16, 0.38),
        latticeA        = latticeA,
        headerHexA      = headerHexA,
        -- E2/E3 v3.7 luminance-normalized pure-class ADD alphas
        bayGlowA        = Clamp(0.036 / Y, 0.068, 0.145),
        watermarkRimA   = Clamp(0.062 / Y, 0.09, 0.24),
        headerHexV37A   = Clamp(0.065 / Y, 0.11, 0.28),
        footerGlowA     = Clamp(0.038 / Y, 0.055, 0.12),
        cardBleedA      = Clamp(0.045 / Y, 0.065, 0.13),
        tabBleedA       = Clamp(0.045 / Y, 0.065, 0.13),
        watermarkMarkA  = Clamp(0.035 * k, 0.028, 0.056),
        watermarkFrameA = Clamp(0.085 * k, 0.068, 0.136),
        vignetteGlowA   = Clamp(0.042 * k, 0.028, 0.064),
        reticleA        = Clamp(0.42 * k, 0.42, 0.62),
        accentText      = { tr, tg, tb, 1 },
        accentLine      = { lr, lg, lb, strokeAlpha },
        accentFill      = { lr, lg, lb, fillAlpha },
        accentGlow      = { lr, lg, lb, glowAlpha },
    }
end

local function SetGradientSafe(tex, orientation, r1, g1, b1, a1, r2, g2, b2, a2)
    if not tex then return end
    if tex.SetColorTexture then tex:SetColorTexture(1, 1, 1, 1) end
    if tex.SetGradient and CreateColor then
        tex:SetGradient(orientation, CreateColor(r1, g1, b1, a1), CreateColor(r2, g2, b2, a2))
    elseif tex.SetColorTexture then
        tex:SetColorTexture((r1 + r2) * 0.5, (g1 + g2) * 0.5, (b1 + b2) * 0.5, (a1 + a2) * 0.5)
    end
end

local function DisablePixelSnap(tex)
    if not tex then return end
    if tex.SetSnapToPixelGrid then tex:SetSnapToPixelGrid(false) end
    if tex.SetTexelSnappingBias then tex:SetTexelSnappingBias(0) end
end

local function SetAdditiveSafe(tex)
    if tex and tex.SetBlendMode then tex:SetBlendMode("ADD") end
end

local function ApplySlice9(tex, margin)
    if not tex then return end
    margin = margin or 14
    if tex.SetTextureSliceMargins then
        tex:SetTextureSliceMargins(margin, margin, margin, margin)
    end
    if tex.SetTextureSliceMode and Enum and Enum.UITextureSliceMode then
        tex:SetTextureSliceMode(Enum.UITextureSliceMode.Stretched)
    end
end

-- Titlebar & Footer ONLY fine horizontal CNC hairline brush (NEVER on sidebar, canvas, cards, rows, or inputs)
local function ApplyBrushedGrain(frame, alpha, subLevel, uPhase)
    if not frame or not frame.CreateTexture then return nil end
    local grain = frame:CreateTexture(nil, "BACKGROUND", nil, subLevel or 1)
    grain:SetAllPoints(true)
    if grain.SetTexture then grain:SetTexture(GRAIN_TEXTURE, "REPEAT", "REPEAT") end
    if uPhase and uPhase ~= 0 then
        local function SyncGrainUV()
            if not grain.SetTexCoord then return end
            local fw = frame.GetWidth and frame:GetWidth() or 0
            local fh = frame.GetHeight and frame:GetHeight() or 0
            local uSpan = (fw and fw > 1) and (fw / 512) or 1.72
            local vSpan = (fh and fh > 1) and (fh / 128) or 0.35
            grain:SetTexCoord(uPhase, uPhase + uSpan, 0, vSpan)
        end
        SyncGrainUV()
        if frame.HookScript then frame:HookScript("OnSizeChanged", SyncGrainUV) end
        grain._uPhase = uPhase
    else
        if grain.SetHorizTile then grain:SetHorizTile(true) end
        if grain.SetVertTile then grain:SetVertTile(true) end
    end
    if grain.SetVertexColor then grain:SetVertexColor(0.80, 0.87, 0.96, alpha or 0.055) end
    DisablePixelSnap(grain)
    frame._grainTex = grain
    return grain
end
UI.ApplyBrushedGrain = ApplyBrushedGrain

-- Content Canvas Void (S1) de-crushed deep satin vertical gradient (#0B101A -> #090D16, zero dark bottom/right vignette)
local function ApplyMatteChassis(frame, alpha, subLevel)
    if not frame or not frame.CreateTexture then return nil end
    local matte = frame:CreateTexture(nil, "BACKGROUND", nil, subLevel or 0)
    matte:SetAllPoints(true)
    local a = Clamp(tonumber(alpha) or 1.00, 0, 1)
    SetGradientSafe(matte, "VERTICAL",
        PALETTE.BG_CANVAS_BOT[1], PALETTE.BG_CANVAS_BOT[2], PALETTE.BG_CANVAS_BOT[3], a,
        PALETTE.BG_CANVAS[1],     PALETTE.BG_CANVAS[2],     PALETTE.BG_CANVAS[3],     a)
    DisablePixelSnap(matte)
    frame._matteTex = matte
    return matte
end
UI.ApplyMatteChassis = ApplyMatteChassis

-- Untinted 9-slice machined plate overlay (nem-plate.tga) over 1px-inset S2/S3 neutral fill
function UI.ApplyMachinedPlate(frame, fillColor, opts)
    if not frame or not frame.CreateTexture then return nil, nil end
    opts = opts or {}
    local bg = fillColor or PALETTE.BG_CARD
    local fill = rawget(frame, "_plateFill")
    if not fill then
        fill = frame:CreateTexture(nil, "BACKGROUND", nil, opts.fillSubLevel or 0)
        fill:SetPoint("TOPLEFT", frame, "TOPLEFT", 1, -1)
        fill:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -1, 1)
        frame._plateFill = fill
    end
    fill:SetColorTexture(bg[1], bg[2], bg[3], bg[4] or 1)

    local plate = rawget(frame, "_plateTex")
    if not plate then
        plate = frame:CreateTexture(nil, opts.plateLayer or "BORDER", nil, opts.plateSubLevel or 2)
        plate:SetAllPoints(true)
        if plate.SetTexture then plate:SetTexture(PLATE_TEXTURE) end
        ApplySlice9(plate, 14)
        DisablePixelSnap(plate)
        frame._plateTex = plate
    end
    if plate.SetVertexColor then plate:SetVertexColor(1, 1, 1, opts.plateAlpha or 1) end
    return fill, plate
end

-- Untinted 9-slice shadowed recessed cavity well overlay (nem-well.tga) over lifted S-1 (6,9,16) fill
function UI.ApplyRecessedWell(frame, opts)
    if not frame or not frame.CreateTexture then return nil, nil end
    opts = opts or {}
    local bg = opts.fillColor or PALETTE.BG_WELL
    local fill = rawget(frame, "_wellFill")
    if not fill then
        fill = frame:CreateTexture(nil, "BACKGROUND", nil, opts.fillSubLevel or 0)
        fill:SetPoint("TOPLEFT", frame, "TOPLEFT", 1, -1)
        fill:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -1, 1)
        frame._wellFill = fill
    end
    fill:SetColorTexture(bg[1], bg[2], bg[3], bg[4] or 1)

    local well = rawget(frame, "_wellTex")
    if not well then
        well = frame:CreateTexture(nil, opts.wellLayer or "BORDER", nil, opts.wellSubLevel or 2)
        well:SetAllPoints(true)
        if well.SetTexture then well:SetTexture(WELL_TEXTURE) end
        ApplySlice9(well, 14)
        DisablePixelSnap(well)
        frame._wellTex = well
    end
    if well.SetVertexColor then well:SetVertexColor(1, 1, 1, opts.wellAlpha or 1) end
    return fill, well
end

-- Reusable additive light-pipe helper (2px solid bottom core + ADD nem-glow bloom)
-- Can be called by FlatButton, /nemsetup, and /nemaddons for uniform v3.5 primary CTAs
function UI.ApplyLightPipe(frame, opts)
    if not frame or not frame.CreateTexture then return nil end
    opts = opts or {}
    local pipe = rawget(frame, "_lightPipe")
    if not pipe then
        local coreH = opts.coreHeight or 2
        local glowH = opts.glowHeight or 16
        local core = frame:CreateTexture(nil, "ARTWORK", nil, 2)
        core:SetHeight(coreH)
        core:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 1, 1)
        core:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -1, 1)

        local glow = frame:CreateTexture(nil, "ARTWORK", nil, 1)
        glow:SetHeight(glowH)
        glow:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 1, 1)
        glow:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -1, 1)
        if glow.SetTexture then glow:SetTexture(GLOW_TEXTURE) end
        SetAdditiveSafe(glow)
        DisablePixelSnap(glow)

        pipe = { core = core, glow = glow }
        frame._lightPipe = pipe
    end

    function pipe:Paint(r, g, b, state)
        local t = UI.ComputeAccentTiers(r, g, b)
        if state == "hidden" then
            self.core:Hide()
            self.glow:Hide()
        elseif state == "disabled" then
            self.core:SetColorTexture(t.lr, t.lg, t.lb, 0.18)
            self.core:Show()
            self.glow:Hide()
        elseif state == "hover" then
            self.core:SetColorTexture(t.lr, t.lg, t.lb, 1.0)
            self.core:Show()
            if self.glow.SetVertexColor then
                self.glow:SetVertexColor(t.lr, t.lg, t.lb, t.pipeHoverA)
            end
            self.glow:Show()
        else
            self.core:SetColorTexture(t.lr, t.lg, t.lb, 0.95)
            self.core:Show()
            if self.glow.SetVertexColor then
                self.glow:SetVertexColor(t.lr, t.lg, t.lb, t.pipeIdleA)
            end
            self.glow:Show()
        end
    end

    return pipe
end

function UI.SetKitCell(tex, cellName)
    if not tex then return tex end
    local cell = KIT_CELLS[cellName] or KIT_CELLS["chevron-down"]
    local pad = 0.002
    local u0 = cell[1] * 0.25 + pad
    local u1 = (cell[1] + 1) * 0.25 - pad
    local v0 = cell[2] * 0.25 + pad
    local v1 = (cell[2] + 1) * 0.25 - pad
    if tex.SetTexCoord then tex:SetTexCoord(u0, u1, v0, v1) end
    return tex
end

local function AttachDropShadow(frame, outset)
    if not frame or not frame.CreateTexture then return nil end
    outset = outset or 18
    local shadow = frame:CreateTexture(nil, "BACKGROUND", nil, -8)
    shadow:SetPoint("TOPLEFT", frame, "TOPLEFT", -outset, outset)
    shadow:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", outset, -outset)
    if shadow.SetTexture then shadow:SetTexture(SHADOW_TEXTURE) end
    ApplySlice9(shadow, 20)
    return shadow
end

local function ApplyFlatBackdrop(frame, bg, br, bgc, bb, ba)
    if not frame or not frame.SetBackdrop then return end
    frame:SetBackdrop(FLAT_BACKDROP)
    if bg then frame:SetBackdropColor(bg[1], bg[2], bg[3], bg[4] or 1) end
    if br then frame:SetBackdropBorderColor(br, bgc, bb, ba or 1) end
end

local function RegisterSpecialFrame(name)
    if type(name) ~= "string" or name == "" or type(UISpecialFrames) ~= "table" then return end
    for _, existing in ipairs(UISpecialFrames) do
        if existing == name then return end
    end
    tinsert(UISpecialFrames, name)
end

-- ============================================================
-- Settings Registration
-- ============================================================
function UI.RegisterCanvas(frame)
    if Settings and Settings.RegisterCanvasLayoutCategory then
        local category = Settings.RegisterCanvasLayoutCategory(frame, frame.name)
        Settings.RegisterAddOnCategory(category)
        return category:GetID()
    elseif InterfaceOptions_AddCategory then
        InterfaceOptions_AddCategory(frame)
    end
end

function UI.OpenCategory(categoryID)
    if categoryID and Settings and Settings.OpenToCategory then
        Settings.OpenToCategory(categoryID)
    end
end

-- ============================================================
-- Serialization (LibSerialize + LibDeflate, optional)
-- ============================================================
local function GetSerializers()
    if not LibStub then return nil end
    local ser = LibStub:GetLibrary("LibSerialize", true)
    local def = LibStub:GetLibrary("LibDeflate", true)
    if ser and def then return ser, def end
    return nil
end

function UI.HasSerializer()
    return GetSerializers() ~= nil
end

function UI.Encode(tbl)
    local ser, def = GetSerializers()
    if not ser then return nil end
    local ok, serialized = pcall(ser.Serialize, ser, tbl)
    if not ok or not serialized then return nil end
    local compressed = def:CompressDeflate(serialized, { level = 9 })
    if not compressed then return nil end
    return def:EncodeForPrint(compressed)
end

function UI.Decode(str)
    local ser, def = GetSerializers()
    if not ser then return nil, "nolibs" end
    if type(str) ~= "string" then return nil, "empty" end
    str = str:gsub("%s", "")
    if str == "" then return nil, "empty" end
    local compressed = def:DecodeForPrint(str)
    if not compressed then return nil, "decode" end
    local serialized = def:DecompressDeflate(compressed)
    if not serialized then return nil, "decompress" end
    local ok, result = ser:Deserialize(serialized)
    if not ok or type(result) ~= "table" then return nil, "deserialize" end
    return result
end

-- ============================================================
-- Profile database (generic, addon-agnostic)
-- ============================================================
local ProfileMixin = {}
local Profile_meta = { __index = ProfileMixin }

-- One-time repair for the release migration that replaced Gotham with Roboto.
-- Kept on the store so later deliberate font selections and imported profiles survive.
function UI.RestoreGothamFont(sv)
    if type(sv) ~= "table" or sv.gothamFontRestored then return end
    local function Restore(profile)
        if type(profile) ~= "table" then return end
        if profile.fontName == "Roboto Condensed Bold" then profile.fontName = "Gotham Narrow Ultra" end
        if type(profile.global) == "table" and profile.global.fontName == "Roboto Condensed Bold" then
            profile.global.fontName = "Gotham Narrow Ultra"
        end
    end
    Restore(sv)
    if type(sv.profiles) == "table" then
        for _, profile in pairs(sv.profiles) do Restore(profile) end
    end
    sv.gothamFontRestored = true
end

function UI.MakeProfileDB(sv, charKey, defaultName)
    defaultName = defaultName or "Default"
    sv.profiles    = sv.profiles or {}
    sv.profileKeys = sv.profileKeys or {}
    local active = sv.profileKeys[charKey]
    if not active or not sv.profiles[active] then active = defaultName end
    sv.profiles[active]      = sv.profiles[active] or {}
    sv.profileKeys[charKey]  = active
    return setmetatable({
        sv = sv, charKey = charKey, defaultName = defaultName, active = active,
    }, Profile_meta)
end

function ProfileMixin:ActiveName()  return self.active end
function ProfileMixin:ActiveTable() return self.sv.profiles[self.active] end

function ProfileMixin:List()
    local out = {}
    for name in pairs(self.sv.profiles) do out[#out + 1] = name end
    table.sort(out, function(a, b) return a:lower() < b:lower() end)
    return out
end

function ProfileMixin:Others()
    local out = {}
    for _, name in ipairs(self:List()) do
        if name ~= self.active then out[#out + 1] = name end
    end
    return out
end

function ProfileMixin:Create(name)
    name = type(name) == "string" and name:match("^%s*(.-)%s*$") or ""
    if name == "" or self.sv.profiles[name] then return false end
    self.sv.profiles[name] = {}
    return true, name
end

function ProfileMixin:SetActive(name)
    if not self.sv.profiles[name] then return false end
    self.sv.profileKeys[self.charKey] = name
    self.active = name
    return true
end

function ProfileMixin:CopyFrom(name)
    if name == self.active or not self.sv.profiles[name] then return false end
    self.sv.profiles[self.active] = CopyTable(self.sv.profiles[name])
    return true
end

function ProfileMixin:Overwrite(tbl)
    if type(tbl) ~= "table" then return false end
    self.sv.profiles[self.active] = CopyTable(tbl)
    return true
end

function ProfileMixin:Delete(name)
    if name == self.active or not self.sv.profiles[name] then return false end
    for ck, pn in pairs(self.sv.profileKeys) do
        if pn == name then self.sv.profileKeys[ck] = self.defaultName end
    end
    self.sv.profiles[name] = nil
    return true
end

-- ============================================================
-- Panel Controller
-- ============================================================
local PanelMixin = {}
local Panel_meta = { __index = PanelMixin }

function PanelMixin:GetAccentTiers()
    local r, g, b = self.theme()
    return UI.ComputeAccentTiers(r, g, b)
end

function PanelMixin:GetLightColor()
    local r, g, b = self.theme()
    return UI.ComputeLightColor(r, g, b)
end

function PanelMixin:ApplyMachinedPlate(frame, fillColor, opts)
    return UI.ApplyMachinedPlate(frame, fillColor, opts)
end

function PanelMixin:ApplyRecessedWell(frame, opts)
    return UI.ApplyRecessedWell(frame, opts)
end

function PanelMixin:ApplyLightPipe(frame, opts)
    local pipe = UI.ApplyLightPipe(frame, opts)
    if pipe then
        local function PaintPipe(r, g, b)
            if frame.IsEnabled and not frame:IsEnabled() then
                pipe:Paint(r, g, b, "disabled")
            else
                pipe:Paint(r, g, b, rawget(frame, "_lightPipeState") or "idle")
            end
        end
        self:TrackColor(PaintPipe)
        PaintPipe(self.theme())
    end
    return pipe
end

function PanelMixin:KitIcon(parent, cellName, size, layer)
    local tex = parent:CreateTexture(nil, layer or "ARTWORK")
    if size then tex:SetSize(size, size) end
    if tex.SetTexture then tex:SetTexture(KIT_TEXTURE) end
    DisablePixelSnap(tex)
    UI.SetKitCell(tex, cellName)
    tex.SetCell = function(s, nextCell)
        return UI.SetKitCell(s, nextCell)
    end
    return tex
end

function PanelMixin:BindBoundedWidth(frame, parent, maxW)
    maxW = maxW or 560
    local function Sync()
        local pw = parent and parent.GetWidth and parent:GetWidth() or 0
        if pw and pw > 1 then
            frame:SetWidth(math_min(pw, maxW))
        else
            frame:SetWidth(maxW)
        end
    end
    Sync()
    if parent and parent.HookScript then
        parent:HookScript("OnSizeChanged", Sync)
    end
    return frame
end

function UI:CreatePanel(opts)
    local P = setmetatable({}, Panel_meta)
    P.theme    = opts.theme or function() return 1, 1, 1 end
    P.floating = opts.floating and true or false
    P._opts    = opts
    P._fs      = {}
    P._boxes   = {}
    P.tabs     = {}
    P.buttons  = {}
    -- Written out rather than as an and/or chain: a callback that returns nil (the caller
    -- asking to keep the inherited font object) made that chain fall through and store the
    -- callback itself as the path, which every later SetFont then rejected.
    if type(opts.uiFont) == "function" then
        P.uiFontPath = opts.uiFont()
    else
        P.uiFontPath = opts.uiFont
    end

    if P.floating then
        local root = CreateFrame("Frame", opts.frameName, UIParent,
            BackdropTemplateMixin and "BackdropTemplate" or nil)
        root.name = opts.name
        local minW = opts.minWidth  or 880
        local minH = opts.minHeight or 560
        local maxW = math_max(minW, opts.maxWidth  or 1280)
        local maxH = math_max(minH, opts.maxHeight or 920)
        P.minWidth  = minW
        P.minHeight = minH
        P.maxWidth  = maxW
        P.maxHeight = maxH

        local initW = Clamp(opts.width  or 880, minW, maxW)
        local initH = Clamp(opts.height or 600, minH, maxH)
        root:SetSize(initW, initH)
        root:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
        root:SetFrameStrata("DIALOG")
        root:SetClampedToScreen(true)
        root:SetMovable(true)
        if root.SetResizable then root:SetResizable(true) end
        if root.SetResizeBounds then
            root:SetResizeBounds(minW, minH, maxW, maxH)
        elseif root.SetMinResize then
            root:SetMinResize(minW, minH)
            if root.SetMaxResize then root:SetMaxResize(maxW, maxH) end
        end
        root:EnableMouse(true)
        root:Hide()

        -- 9-slice soft outer drop shadow extending 18px outside all 4 edges (M8 boosted 0.86 alpha)
        P.shadowTex = AttachDropShadow(root, 18)

        ApplyFlatBackdrop(root, PALETTE.BG_CANVAS, 1, 1, 1, 0.11)
        RegisterSpecialFrame(opts.frameName)
        P.root = root

        -- Titlebar (46px) with CNC hairline brush + H1 emblem hex collar + top hairline + top-left radial studio spotlight
        local titleBar = CreateFrame("Frame", nil, root,
            BackdropTemplateMixin and "BackdropTemplate" or nil)
        titleBar:SetHeight(46)
        titleBar:SetPoint("TOPLEFT", root, "TOPLEFT", 1, -1)
        titleBar:SetPoint("TOPRIGHT", root, "TOPRIGHT", -1, -1)
        if titleBar.SetClipsChildren then titleBar:SetClipsChildren(true) end
        ApplyFlatBackdrop(titleBar, PALETTE.BG_CHROME, 0, 0, 0, 0)
        ApplyBrushedGrain(titleBar, 0.055, 1)
        titleBar:EnableMouse(true)
        titleBar:RegisterForDrag("LeftButton")
        titleBar:SetScript("OnDragStart", function() root:StartMoving() end)
        titleBar:SetScript("OnDragStop", function() root:StopMovingOrSizing() end)
        P.titleBar = titleBar

        -- H1: Upgraded 2x single-layer flat-top 2D emblem hex collar (260x44, ADD, pure live class color)
        -- Uses top 512x88 artwork of power-of-2 512x128 nem-header-hex.tga via SetTexCoord(0, 1, 0, 88/128)
        local headerHex = titleBar:CreateTexture(nil, "BACKGROUND", nil, 2)
        headerHex:SetSize(260, 44)
        headerHex:SetPoint("TOPLEFT", titleBar, "TOPLEFT", 0, 0)
        if headerHex.SetTexture then headerHex:SetTexture(HEADER_HEX_TEXTURE, "CLAMP", "CLAMP") end
        if headerHex.SetTexCoord then headerHex:SetTexCoord(0, 1, 0, 88 / 128) end
        SetAdditiveSafe(headerHex)
        DisablePixelSnap(headerHex)
        P.headerHexTex = headerHex

        -- E2: Widened 360px top-left radial additive studio spotlight so full 260px H1 span stays gently illuminated
        local studioGlow = titleBar:CreateTexture(nil, "ARTWORK", nil, -1)
        studioGlow:SetSize(360, 46)
        studioGlow:SetPoint("TOPLEFT", titleBar, "TOPLEFT", -48, 0)
        if studioGlow.SetTexture then studioGlow:SetTexture(GLOW_TEXTURE) end
        if studioGlow.SetTexCoord then studioGlow:SetTexCoord(0, 1, 1, 0) end
        SetAdditiveSafe(studioGlow)
        DisablePixelSnap(studioGlow)
        P.studioGlow = studioGlow

        -- E3: 2px top class pipe + 1px white ADD specular hairline (0.08) + 14px top sheen (0.045 -> 0)
        local topHairline = root:CreateTexture(nil, "OVERLAY", nil, 2)
        topHairline:SetHeight(2)
        topHairline:SetPoint("TOPLEFT", root, "TOPLEFT", 0, 0)
        topHairline:SetPoint("TOPRIGHT", root, "TOPRIGHT", 0, 0)
        P.topHairline = topHairline

        local titleSpecular = titleBar:CreateTexture(nil, "ARTWORK", nil, 1)
        titleSpecular:SetHeight(1)
        titleSpecular:SetPoint("TOPLEFT", titleBar, "TOPLEFT", 0, -1)
        titleSpecular:SetPoint("TOPRIGHT", titleBar, "TOPRIGHT", 0, -1)
        titleSpecular:SetColorTexture(1, 1, 1, 0.08)
        SetAdditiveSafe(titleSpecular)
        P.titleSpecular = titleSpecular

        local titleSheen = titleBar:CreateTexture(nil, "ARTWORK", nil, 0)
        titleSheen:SetHeight(14)
        titleSheen:SetPoint("TOPLEFT", titleBar, "TOPLEFT", 0, -2)
        titleSheen:SetPoint("TOPRIGHT", titleBar, "TOPRIGHT", 0, -2)
        SetGradientSafe(titleSheen, "VERTICAL", 1, 1, 1, 0, 1, 1, 1, 0.045)
        SetAdditiveSafe(titleSheen)
        P.titleSheen = titleSheen

        P:TrackColor(function(r, g, b)
            local t = UI.ComputeAccentTiers(r, g, b)
            topHairline:SetColorTexture(t.lr, t.lg, t.lb, t.topLineAlpha)
            if studioGlow.SetVertexColor then
                studioGlow:SetVertexColor(t.r, t.g, t.b, Clamp(0.095 / t.Y, 0.14, 0.30))
            end
            if headerHex.SetVertexColor then
                headerHex:SetVertexColor(t.r, t.g, t.b, t.headerHexV37A)
            end
        end)

        -- Milled bottom groove (1px dark cut + 1px faint specular edge)
        local titleGrooveDark = titleBar:CreateTexture(nil, "ARTWORK", nil, 1)
        titleGrooveDark:SetHeight(1)
        titleGrooveDark:SetPoint("BOTTOMLEFT", titleBar, "BOTTOMLEFT", 0, 1)
        titleGrooveDark:SetPoint("BOTTOMRIGHT", titleBar, "BOTTOMRIGHT", 0, 1)
        titleGrooveDark:SetColorTexture(0, 0, 0, 0.65)
        P.titleGrooveDark = titleGrooveDark

        local titleDiv = titleBar:CreateTexture(nil, "ARTWORK", nil, 1)
        titleDiv:SetHeight(1)
        titleDiv:SetPoint("BOTTOMLEFT", titleBar, "BOTTOMLEFT", 0, 0)
        titleDiv:SetPoint("BOTTOMRIGHT", titleBar, "BOTTOMRIGHT", 0, 0)
        titleDiv:SetColorTexture(PALETTE.BORDER_NEUTRAL[1], PALETTE.BORDER_NEUTRAL[2],
            PALETTE.BORDER_NEUTRAL[3], PALETTE.BORDER_NEUTRAL[4])
        P.titleDiv = titleDiv

        -- Recessed hexagonal emblem bezel seat (36x36 nem-seat.tga) + dual-layer emblem (26x26) (M6)
        local leftAnchor = titleBar
        local leftOffset = 12
        if opts.emblemFrame or opts.emblemMark then
            local seatBox = CreateFrame("Frame", nil, titleBar)
            seatBox:SetSize(36, 36)
            seatBox:SetPoint("LEFT", titleBar, "LEFT", 10, 0)
            local seatTex = seatBox:CreateTexture(nil, "ARTWORK", nil, -1)
            seatTex:SetAllPoints(true)
            if seatTex.SetTexture then seatTex:SetTexture(SEAT_TEXTURE) end
            DisablePixelSnap(seatTex)
            seatBox.seatTex = seatTex
            P.emblemSeat = seatTex

            local emblemBox = CreateFrame("Frame", nil, seatBox)
            emblemBox:SetSize(26, 26)
            emblemBox:SetPoint("CENTER", seatBox, "CENTER", 0, 0)
            if opts.emblemFrame then
                local frameTex = emblemBox:CreateTexture(nil, "ARTWORK", nil, 0)
                frameTex:SetAllPoints(true)
                frameTex:SetTexture(opts.emblemFrame)
                DisablePixelSnap(frameTex)
                emblemBox.frameTex = frameTex
            end
            if opts.emblemMark then
                local markTex = emblemBox:CreateTexture(nil, "ARTWORK", nil, 1)
                markTex:SetAllPoints(true)
                markTex:SetTexture(opts.emblemMark)
                DisablePixelSnap(markTex)
                P:TrackColor(function(r, g, b)
                    local lr, lg, lb = UI.ComputeLightColor(r, g, b)
                    markTex:SetVertexColor(lr, lg, lb, 1)
                end)
                emblemBox.markTex = markTex
            end
            seatBox.emblemBox = emblemBox
            P.logoFrame = seatBox
            leftAnchor = seatBox
            leftOffset = 8
        elseif opts.logo then
            local seatBox = CreateFrame("Frame", nil, titleBar)
            seatBox:SetSize(36, 36)
            seatBox:SetPoint("LEFT", titleBar, "LEFT", 10, 0)
            local seatTex = seatBox:CreateTexture(nil, "ARTWORK", nil, -1)
            seatTex:SetAllPoints(true)
            if seatTex.SetTexture then seatTex:SetTexture(SEAT_TEXTURE) end
            DisablePixelSnap(seatTex)
            seatBox.seatTex = seatTex
            P.emblemSeat = seatTex

            local logoTex = seatBox:CreateTexture(nil, "ARTWORK", nil, 1)
            logoTex:SetSize(22, 22)
            logoTex:SetPoint("CENTER", seatBox, "CENTER", 0, 0)
            logoTex:SetTexture(opts.logo)
            DisablePixelSnap(logoTex)
            P:TrackColor(function(r, g, b)
                local lr, lg, lb = UI.ComputeLightColor(r, g, b)
                logoTex:SetVertexColor(lr, lg, lb, 1)
            end)
            P.logoFrame = seatBox
            leftAnchor = seatBox
            leftOffset = 8
        end

        -- Pure-white title + dynamic full-title-width milled seam & tapered additive enamel trace (M6)
        local title = titleBar:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
        if leftAnchor == titleBar then
            title:SetPoint("LEFT", titleBar, "LEFT", leftOffset, 3)
        else
            title:SetPoint("LEFT", leftAnchor, "RIGHT", leftOffset, 3)
        end
        P:Reface(title, 15, "")
        title:SetText(opts.title or opts.name or "")
        title:SetTextColor(1, 1, 1, 1)
        P.titleFS = title

        local milledSeam = titleBar:CreateTexture(nil, "ARTWORK", nil, 1)
        milledSeam:SetHeight(12)
        milledSeam:SetPoint("TOPLEFT", title, "BOTTOMLEFT", -2, 3)
        if milledSeam.SetTexture then milledSeam:SetTexture(MILLED_SEAM_TEXTURE) end
        DisablePixelSnap(milledSeam)
        P.milledSeam = milledSeam

        -- R3-8: Full-title milled-seam enamel glow — solid core across first 65% of titleWidth + 35%+24px right taper
        local lightTrace = titleBar:CreateTexture(nil, "ARTWORK", nil, 2)
        lightTrace:SetHeight(2)
        lightTrace:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -2)
        SetAdditiveSafe(lightTrace)
        P.lightTrace = lightTrace
        P.lightTraceCore = lightTrace

        local lightTraceFade = titleBar:CreateTexture(nil, "ARTWORK", nil, 2)
        lightTraceFade:SetHeight(2)
        lightTraceFade:SetPoint("TOPLEFT", lightTrace, "TOPRIGHT", 0, 0)
        SetAdditiveSafe(lightTraceFade)
        P.lightTraceFade = lightTraceFade

        -- R4-6: End glowing title underline trace at titleWidth + 8px so it never underlines /slash
        local function SyncTitleSeamWidth()
            local tw = (title.GetUnboundedStringWidth and title:GetUnboundedStringWidth())
                or (title.GetStringWidth and title:GetStringWidth()) or 110
            local totalTraceW = math_max(60, math_ceil(tw + 8))
            local coreW = math_max(36, math_ceil(totalTraceW * 0.65))
            local fadeW = math_max(20, totalTraceW - coreW)
            milledSeam:SetWidth(math_max(68, totalTraceW + 4))
            lightTrace:SetWidth(coreW)
            lightTraceFade:SetWidth(fadeW)
        end
        SyncTitleSeamWidth()
        P._syncTitleSeam = SyncTitleSeamWidth

        P:TrackColor(function(r, g, b)
            local t = UI.ComputeAccentTiers(r, g, b)
            lightTrace:SetColorTexture(t.lr, t.lg, t.lb, t.traceAlpha)
            SetGradientSafe(lightTraceFade, "HORIZONTAL", t.lr, t.lg, t.lb, t.traceAlpha, t.lr, t.lg, t.lb, 0)
        end)

        if opts.slashHint then
            local slash = titleBar:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
            slash:SetPoint("LEFT", title, "RIGHT", 8, -1)
            P:Reface(slash, 11, "")
            slash:SetText(opts.slashHint)
            slash:SetTextColor(PALETTE.TEXT_SLASH[1], PALETTE.TEXT_SLASH[2], PALETTE.TEXT_SLASH[3], 1)
            P.slashFS = slash
        end

        -- Flat 26x26 close button with close-x glyph (red tint on hover)
        local closeBtn = CreateFrame("Button", nil, titleBar,
            BackdropTemplateMixin and "BackdropTemplate" or nil)
        closeBtn:SetSize(26, 26)
        closeBtn:SetPoint("RIGHT", titleBar, "RIGHT", -9, 0)
        ApplyFlatBackdrop(closeBtn, { 0, 0, 0, 0 }, 0, 0, 0, 0)
        local closeIcon = P:KitIcon(closeBtn, "close-x", 10, "OVERLAY")
        closeIcon:SetPoint("CENTER", closeBtn, "CENTER", 0, 0)
        closeIcon:SetVertexColor(PALETTE.TEXT_SECONDARY[1], PALETTE.TEXT_SECONDARY[2], PALETTE.TEXT_SECONDARY[3], 1)
        closeBtn:SetScript("OnEnter", function()
            if closeBtn.SetBackdropColor then closeBtn:SetBackdropColor(0.78, 0.18, 0.18, 0.30) end
            if closeBtn.SetBackdropBorderColor then closeBtn:SetBackdropBorderColor(0.94, 0.27, 0.27, 0.55) end
            closeIcon:SetVertexColor(1, 1, 1, 1)
        end)
        closeBtn:SetScript("OnLeave", function()
            if closeBtn.SetBackdropColor then closeBtn:SetBackdropColor(0, 0, 0, 0) end
            if closeBtn.SetBackdropBorderColor then closeBtn:SetBackdropBorderColor(0, 0, 0, 0) end
            closeIcon:SetVertexColor(PALETTE.TEXT_SECONDARY[1], PALETTE.TEXT_SECONDARY[2], PALETTE.TEXT_SECONDARY[3], 1)
        end)
        closeBtn:SetScript("OnClick", function() root:Hide() end)
        closeBtn.icon = closeIcon
        P.closeBtn = closeBtn

        -- Spec/Mode pill: machined S3 plate + H2 8x8 hex micro-glyph + white text, 12px left of close button
        local specBadge = CreateFrame("Frame", nil, titleBar,
            BackdropTemplateMixin and "BackdropTemplate" or nil)
        specBadge:SetHeight(24)
        specBadge:SetPoint("RIGHT", closeBtn, "LEFT", -12, 0)
        ApplyFlatBackdrop(specBadge, { 0, 0, 0, 0 }, 0, 0, 0, 0)
        UI.ApplyMachinedPlate(specBadge, PALETTE.BG_RAISED)
        local specDot = specBadge:CreateTexture(nil, "ARTWORK")
        specDot:SetSize(8, 8)
        specDot:SetPoint("LEFT", specBadge, "LEFT", 8, 0)
        if specDot.SetTexture then specDot:SetTexture(HEX_DOT_TEXTURE) end
        DisablePixelSnap(specDot)
        local specFS = specBadge:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        specFS:SetPoint("LEFT", specDot, "RIGHT", 6, 0)
        P:Reface(specFS, 11, "")
        specFS:SetTextColor(1, 1, 1, 1)
        P:TrackColor(function(r, g, b)
            local lr, lg, lb = UI.ComputeLightColor(r, g, b)
            if specDot.SetVertexColor then specDot:SetVertexColor(lr, lg, lb, 1) end
        end)
        specBadge.label = specFS
        specBadge.dot = specDot
        specBadge:Hide()
        P.specBadge = specBadge

        -- Footer bar (44px) with CNC hairline brush (0.038 alpha, 0.37 U-phase) + E3 specular rail + diagonal class light echo
        local footerBar = CreateFrame("Frame", nil, root,
            BackdropTemplateMixin and "BackdropTemplate" or nil)
        footerBar:SetHeight(44)
        footerBar:SetPoint("BOTTOMLEFT", root, "BOTTOMLEFT", 1, 1)
        footerBar:SetPoint("BOTTOMRIGHT", root, "BOTTOMRIGHT", -1, 1)
        if footerBar.SetClipsChildren then footerBar:SetClipsChildren(true) end
        ApplyFlatBackdrop(footerBar, PALETTE.BG_CHROME, 0, 0, 0, 0)
        ApplyBrushedGrain(footerBar, 0.038, 1, 0.37)

        local footerGrooveDark = footerBar:CreateTexture(nil, "ARTWORK", nil, 1)
        footerGrooveDark:SetHeight(1)
        footerGrooveDark:SetPoint("TOPLEFT", footerBar, "TOPLEFT", 0, 0)
        footerGrooveDark:SetPoint("TOPRIGHT", footerBar, "TOPRIGHT", 0, 0)
        footerGrooveDark:SetColorTexture(0, 0, 0, 0.65)
        P.footerGrooveDark = footerGrooveDark

        -- E3: 1px white ADD specular line (0.07) on Footer top edge + 10px bottom shadow (0 -> 0.30)
        local footerSpecular = footerBar:CreateTexture(nil, "ARTWORK", nil, 2)
        footerSpecular:SetHeight(1)
        footerSpecular:SetPoint("TOPLEFT", footerBar, "TOPLEFT", 0, -1)
        footerSpecular:SetPoint("TOPRIGHT", footerBar, "TOPRIGHT", 0, -1)
        footerSpecular:SetColorTexture(1, 1, 1, 0.07)
        SetAdditiveSafe(footerSpecular)
        P.footerSpecular = footerSpecular

        local footerBottomShadow = footerBar:CreateTexture(nil, "ARTWORK", nil, 0)
        footerBottomShadow:SetHeight(10)
        footerBottomShadow:SetPoint("BOTTOMLEFT", footerBar, "BOTTOMLEFT", 0, 0)
        footerBottomShadow:SetPoint("BOTTOMRIGHT", footerBar, "BOTTOMRIGHT", 0, 0)
        SetGradientSafe(footerBottomShadow, "VERTICAL", 0, 0, 0, 0.30, 0, 0, 0, 0)
        P.footerBottomShadow = footerBottomShadow

        -- E3: Footer right-side 320x44 diagonal class light echo (ADD, Clamp(0.038/Y, 0.055, 0.12))
        local footerGlow = footerBar:CreateTexture(nil, "BACKGROUND", nil, 2)
        footerGlow:SetSize(320, 44)
        footerGlow:SetPoint("BOTTOMRIGHT", footerBar, "BOTTOMRIGHT", 0, 0)
        if footerGlow.SetTexture then footerGlow:SetTexture(GLOW_TEXTURE) end
        if footerGlow.SetTexCoord then footerGlow:SetTexCoord(0, 0.5, 0, 1) end
        SetAdditiveSafe(footerGlow)
        DisablePixelSnap(footerGlow)
        P.footerGlow = footerGlow

        P:TrackColor(function(r, g, b)
            local t = UI.ComputeAccentTiers(r, g, b)
            if footerGlow.SetVertexColor then
                footerGlow:SetVertexColor(t.r, t.g, t.b, t.footerGlowA)
            end
        end)

        local footerDiv = footerBar:CreateTexture(nil, "ARTWORK", nil, 1)
        footerDiv:SetHeight(1)
        footerDiv:SetPoint("TOPLEFT", footerBar, "TOPLEFT", 0, -1)
        footerDiv:SetPoint("TOPRIGHT", footerBar, "TOPRIGHT", 0, -1)
        footerDiv:SetColorTexture(PALETTE.BORDER_NEUTRAL[1], PALETTE.BORDER_NEUTRAL[2],
            PALETTE.BORDER_NEUTRAL[3], PALETTE.BORDER_NEUTRAL[4])
        P.footerBar = footerBar

        -- R4-1 & R4-3: Guarantee leading 'v' prefix and fixed 64px right-aligned slot so Restore Defaults never shifts
        if opts.version then
            local vStr = tostring(opts.version)
            if vStr ~= "" and not vStr:match("^[vV]") then
                vStr = "v" .. vStr
            end
            local ver = footerBar:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
            ver:SetWidth(64)
            ver:SetJustifyH("RIGHT")
            ver:SetPoint("RIGHT", footerBar, "RIGHT", -24, 0)
            ver:SetText(vStr)
            ver:SetTextColor(PALETTE.TEXT_VERSION[1], PALETTE.TEXT_VERSION[2], PALETTE.TEXT_VERSION[3], 1)
            P:Reface(ver, 11, "")
            P.versionFS = ver
        end

        -- Bottom-right resize grip inset 4px inward from window border (M8)
        local grip = CreateFrame("Button", nil, root)
        grip:SetSize(16, 16)
        grip:SetPoint("BOTTOMRIGHT", root, "BOTTOMRIGHT", -4, 4)
        grip:SetFrameLevel((footerBar:GetFrameLevel() or 0) + 5)
        grip:EnableMouse(true)
        local gripIcon = P:KitIcon(grip, "resize-grip", 11, "OVERLAY")
        gripIcon:SetPoint("BOTTOMRIGHT", grip, "BOTTOMRIGHT", -2, 2)
        local gripHovered = false
        local function PaintGrip(r, g, b)
            if gripHovered then
                local t = UI.ComputeAccentTiers(r, g, b)
                gripIcon:SetVertexColor(t.lr, t.lg, t.lb, t.strokeAlpha)
            else
                gripIcon:SetVertexColor(1, 1, 1, 0.28)
            end
        end
        P:TrackColor(PaintGrip)
        PaintGrip(P.theme())
        grip:SetScript("OnEnter", function()
            gripHovered = true
            PaintGrip(P.theme())
        end)
        grip:SetScript("OnLeave", function()
            gripHovered = false
            PaintGrip(P.theme())
        end)
        grip:SetScript("OnMouseDown", function(_, button)
            if button == "LeftButton" and root.StartSizing then
                root:StartSizing("BOTTOMRIGHT")
            end
        end)
        grip:SetScript("OnMouseUp", function()
            if root.StopMovingOrSizing then root:StopMovingOrSizing() end
            local rw = math_max(root:GetWidth() or minW, minW)
            local rh = math_max(root:GetHeight() or minH, minH)
            if (root:GetWidth() or 0) < minW or (root:GetHeight() or 0) < minH then
                root:SetSize(rw, rh)
            end
            if opts.onResize then opts.onResize(rw, rh) end
        end)
        P.resizeGrip = grip

        -- Body container (168px smooth satin anodized sidebar rail [NO grain, NO H3 hex] + clipped bead-blasted S1 bay)
        local body = CreateFrame("Frame", nil, root)
        body:SetPoint("TOPLEFT", titleBar, "BOTTOMLEFT", 0, 0)
        body:SetPoint("BOTTOMRIGHT", footerBar, "TOPRIGHT", 0, 0)
        P.body = body

        local sidebar = CreateFrame("Frame", nil, body,
            BackdropTemplateMixin and "BackdropTemplate" or nil)
        sidebar:SetWidth(168)
        sidebar:SetPoint("TOPLEFT", body, "TOPLEFT", 0, 0)
        sidebar:SetPoint("BOTTOMLEFT", body, "BOTTOMLEFT", 0, 0)
        ApplyFlatBackdrop(sidebar, PALETTE.BG_SIDEBAR_TOP, 0, 0, 0, 0)
        local sidebarGrad = sidebar:CreateTexture(nil, "BACKGROUND", nil, 0)
        sidebarGrad:SetAllPoints(true)
        SetGradientSafe(sidebarGrad, "VERTICAL",
            PALETTE.BG_SIDEBAR_BOT[1], PALETTE.BG_SIDEBAR_BOT[2], PALETTE.BG_SIDEBAR_BOT[3], 1.00,
            PALETTE.BG_SIDEBAR_TOP[1], PALETTE.BG_SIDEBAR_TOP[2], PALETTE.BG_SIDEBAR_TOP[3], 1.00)
        P.sidebarGrad = sidebarGrad
        local sidebarRightBevel = sidebar:CreateTexture(nil, "ARTWORK", nil, 0)
        sidebarRightBevel:SetWidth(1)
        sidebarRightBevel:SetPoint("TOPRIGHT", sidebar, "TOPRIGHT", -1, 0)
        sidebarRightBevel:SetPoint("BOTTOMRIGHT", sidebar, "BOTTOMRIGHT", -1, 0)
        sidebarRightBevel:SetColorTexture(1, 1, 1, 0.09)
        P.sidebarRightBevel = sidebarRightBevel

        local sideDiv = sidebar:CreateTexture(nil, "ARTWORK", nil, 1)
        sideDiv:SetWidth(1)
        sideDiv:SetPoint("TOPRIGHT", sidebar, "TOPRIGHT", 0, 0)
        sideDiv:SetPoint("BOTTOMRIGHT", sidebar, "BOTTOMRIGHT", 0, 0)
        sideDiv:SetColorTexture(PALETTE.BORDER_NEUTRAL[1], PALETTE.BORDER_NEUTRAL[2],
            PALETTE.BORDER_NEUTRAL[3], PALETTE.BORDER_NEUTRAL[4])
        P.sidebar = sidebar
        P.tabBar  = sidebar -- alias so legacy code checking panel.tabBar works safely

        local quickCard = CreateFrame("Frame", nil, sidebar,
            BackdropTemplateMixin and "BackdropTemplate" or nil)
        quickCard:SetPoint("BOTTOMLEFT", sidebar, "BOTTOMLEFT", 8, 10)
        quickCard:SetPoint("BOTTOMRIGHT", sidebar, "BOTTOMRIGHT", -8, 10)
        quickCard:SetHeight(1)
        ApplyFlatBackdrop(quickCard, { 0, 0, 0, 0 }, 0, 0, 0, 0)
        UI.ApplyMachinedPlate(quickCard, PALETTE.BG_CARD)
        quickCard:Hide()
        P.quickCard = quickCard
        P._quickRows = {}

        local mainArea = CreateFrame("Frame", nil, body,
            BackdropTemplateMixin and "BackdropTemplate" or nil)
        mainArea:SetPoint("TOPLEFT", sidebar, "TOPRIGHT", 0, 0)
        mainArea:SetPoint("BOTTOMRIGHT", body, "BOTTOMRIGHT", 0, 0)
        if mainArea.SetClipsChildren then mainArea:SetClipsChildren(true) end
        ApplyFlatBackdrop(mainArea, PALETTE.BG_CANVAS, 0, 0, 0, 0)
        ApplyMatteChassis(mainArea, 1.00, 0)

        -- E2: Pure-class dithered bay light (nem-bayglow.tga, 460x380, BOTTOMRIGHT +24,-24, ADD, pure live class RGB)
        -- Always visible below opaque S2 cards; ZERO dark bottom/right vignette!
        local bayGlowTex = mainArea:CreateTexture(nil, "BACKGROUND", nil, 1)
        bayGlowTex:SetSize(460, 380)
        bayGlowTex:SetPoint("BOTTOMRIGHT", mainArea, "BOTTOMRIGHT", 24, -24)
        if bayGlowTex.SetTexture then bayGlowTex:SetTexture(BAYGLOW_TEXTURE, "CLAMP", "CLAMP") end
        SetAdditiveSafe(bayGlowTex)
        DisablePixelSnap(bayGlowTex)
        P.bayGlowTex = bayGlowTex

        -- E2: 2-pass Laser-Etched Addon Emblem Watermark (256x256, BOTTOMRIGHT +28,-26)
        local wmPath = opts.watermarkTexture or WATERMARK_TEXTURE

        local watermarkShadowTex = mainArea:CreateTexture(nil, "BACKGROUND", nil, 2)
        watermarkShadowTex:SetSize(256, 256)
        watermarkShadowTex:SetPoint("BOTTOMRIGHT", mainArea, "BOTTOMRIGHT", 29.5, -27.5)
        if watermarkShadowTex.SetTexture then watermarkShadowTex:SetTexture(wmPath, "CLAMP", "CLAMP") end
        if watermarkShadowTex.SetBlendMode then watermarkShadowTex:SetBlendMode("BLEND") end
        if watermarkShadowTex.SetVertexColor then watermarkShadowTex:SetVertexColor(0, 0, 0, 0.40) end
        DisablePixelSnap(watermarkShadowTex)
        P.watermarkShadowTex = watermarkShadowTex

        local watermarkRimTex = mainArea:CreateTexture(nil, "BACKGROUND", nil, 3)
        watermarkRimTex:SetSize(256, 256)
        watermarkRimTex:SetPoint("BOTTOMRIGHT", mainArea, "BOTTOMRIGHT", 28, -26)
        if watermarkRimTex.SetTexture then watermarkRimTex:SetTexture(wmPath, "CLAMP", "CLAMP") end
        SetAdditiveSafe(watermarkRimTex)
        DisablePixelSnap(watermarkRimTex)
        P.watermarkRimTex = watermarkRimTex
        P.watermarkTex = watermarkRimTex

        P:TrackColor(function(r, g, b)
            local t = UI.ComputeAccentTiers(r, g, b)
            if bayGlowTex.SetVertexColor then
                bayGlowTex:SetVertexColor(t.r, t.g, t.b, t.bayGlowA)
            end
            if watermarkRimTex.SetVertexColor then
                local wr = 0.85 * t.r + 0.15
                local wg = 0.85 * t.g + 0.15
                local wb = 0.85 * t.b + 0.15
                watermarkRimTex:SetVertexColor(wr, wg, wb, t.watermarkRimA)
            end
        end)
        P.latticeTex = nil
        P.studioVignetteGlow = nil
        P.studioVignetteBottom = nil
        P.studioVignetteRight = nil

        -- Soft 8px top & left recessed bay inner shadows + 4px sidebar right cast shadow onto the S1 bay (E1)
        local bayTopShadow = mainArea:CreateTexture(nil, "BACKGROUND", nil, 5)
        bayTopShadow:SetHeight(8)
        bayTopShadow:SetPoint("TOPLEFT", mainArea, "TOPLEFT", 0, 0)
        bayTopShadow:SetPoint("TOPRIGHT", mainArea, "TOPRIGHT", 0, 0)
        SetGradientSafe(bayTopShadow, "VERTICAL", 0, 0, 0, 0, 0, 0, 0, 0.44)
        P.bayTopShadow = bayTopShadow

        local bayLeftShadow = mainArea:CreateTexture(nil, "BACKGROUND", nil, 5)
        bayLeftShadow:SetWidth(8)
        bayLeftShadow:SetPoint("TOPLEFT", mainArea, "TOPLEFT", 0, 0)
        bayLeftShadow:SetPoint("BOTTOMLEFT", mainArea, "BOTTOMLEFT", 0, 0)
        SetGradientSafe(bayLeftShadow, "HORIZONTAL", 0, 0, 0, 0.44, 0, 0, 0, 0)
        P.bayLeftShadow = bayLeftShadow

        local sidebarCastShadow = mainArea:CreateTexture(nil, "BACKGROUND", nil, 6)
        sidebarCastShadow:SetWidth(4)
        sidebarCastShadow:SetPoint("TOPLEFT", mainArea, "TOPLEFT", 0, 0)
        sidebarCastShadow:SetPoint("BOTTOMLEFT", mainArea, "BOTTOMLEFT", 0, 0)
        SetGradientSafe(sidebarCastShadow, "HORIZONTAL", 0, 0, 0, 0.42, 0, 0, 0, 0)
        P.sidebarCastShadow = sidebarCastShadow

        if mainArea.HookScript then
            mainArea:HookScript("OnSizeChanged", function()
                P:UpdateWatermarkOcclusion()
            end)
        end

        P.mainArea = mainArea

        local clampingSize = false
        local function ClampRootSize(w, h)
            local rw = w or (root.GetWidth and root:GetWidth()) or minW
            local rh = h or (root.GetHeight and root:GetHeight()) or minH
            local cw = math_max(rw, minW)
            local ch = math_max(rh, minH)
            if not clampingSize and ((rw > 0 and rw < minW) or (rh > 0 and rh < minH)) then
                clampingSize = true
                root:SetSize(cw, ch)
                clampingSize = false
            end
            return cw, ch
        end

        root:SetScript("OnSizeChanged", function(_, w, h)
            if clampingSize then return end
            local cw, ch = ClampRootSize(w, h)
            P:LayoutButtons()
            if opts.onResize then opts.onResize(cw, ch) end
        end)

        root:SetScript("OnShow", function()
            ClampRootSize()
            if P._syncTitleSeam then P._syncTitleSeam() end
            P:RefreshTheme()
            P:UpdateWatermarkOcclusion()
            if P._specBadgeText then P:SetSpecBadge(P._specBadgeText) end
            if P.onShow then P.onShow() end
        end)

        root:SetScript("OnHide", function()
            if P._closeDropdownMenu then P._closeDropdownMenu() end
        end)

        P:RefreshTheme()
        return P
    end

    local root = CreateFrame("Frame", opts.frameName, UIParent)
    root.name = opts.name
    P.root = root

    local title = root:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOP", root, "TOP", 0, -16)
    -- No uiFont means the caller wants the inherited font object kept, which is what a
    -- locale whose script the bundled font lacks needs. Do not reach for GetFont to keep
    -- the title big in that case: on a CJK client it hands back a path SetFont rejects.
    -- Swap to a larger font object instead, so the client's own script coverage survives.
    if P.uiFontPath then
        P:Reface(title, 20, "OUTLINE")
    else
        title:SetFontObject("GameFontNormalHuge")
    end
    title:SetText(opts.title or opts.name)
    P._fs[#P._fs + 1] = { fs = title, alpha = 1 }

    if opts.version then
        local ver = root:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        ver:SetPoint("BOTTOMRIGHT", root, "BOTTOMRIGHT", -20, 12)
        ver:SetText(opts.version)
        ver:SetTextColor(0.5, 0.5, 0.5)
        P:Reface(ver)
        -- Kept so the bottom button row can lay itself out around this label.
        P.versionFS = ver
    end

    local headerBottom = title
    if opts.description then
        local desc = root:CreateFontString(nil, "OVERLAY", "GameFontWhite")
        desc:SetPoint("TOP", title, "BOTTOM", 0, -6)
        desc:SetWidth(560)
        desc:SetJustifyH("CENTER")
        desc:SetText(opts.description)
        desc:SetTextColor(0.75, 0.75, 0.75)
        P:Reface(desc)
        headerBottom = desc
    end

    local tabBar = CreateFrame("Frame", nil, root)
    tabBar:SetPoint("TOP",   headerBottom, "BOTTOM", 0, -12)
    tabBar:SetPoint("LEFT",  root, "LEFT",  16, 0)
    tabBar:SetPoint("RIGHT", root, "RIGHT", -16, 0)
    tabBar:SetHeight(24)
    P.tabBar = tabBar

    local tabDivider = tabBar:CreateTexture(nil, "ARTWORK")
    tabDivider:SetHeight(1)
    tabDivider:SetPoint("BOTTOMLEFT",  tabBar, "BOTTOMLEFT",  4, 0)
    tabDivider:SetPoint("BOTTOMRIGHT", tabBar, "BOTTOMRIGHT", -4, 0)
    tabDivider:SetColorTexture(1, 1, 1, 0.15)

    root:SetScript("OnShow", function()
        P:RefreshTheme()
        if P.onShow then P.onShow() end
    end)

    return P
end

-- ============================================================
-- Theme
-- ============================================================
function PanelMixin:Track(obj, kind, alpha)
    if kind == "border" then
        self._boxes[#self._boxes + 1] = obj
    else
        self._fs[#self._fs + 1] = { fs = obj, alpha = alpha or 1 }
    end
end

function PanelMixin:TrackColor(fn)
    self._fs[#self._fs + 1] = { setColor = fn }
end

-- Multi-alphabet FontFamily fallback so Latin UI fonts (e.g. Prototype.ttf) render
-- Cyrillic, Korean, Simplified Chinese, and Traditional Chinese via Blizzard's live
-- per-alphabet fonts instead of tofu boxes, while preserving Latin typography.
local FONT_FAMILY_ALPHABETS = {
    "roman", "korean", "simplifiedchinese", "traditionalchinese", "russian",
}
local fontFamilyStockFiles = nil
local fontFamilyCache = {}
local fontFamilySerial = 0
local fontFamilyPrefix = tostring(ADDON_NAME or "Nem"):gsub("[^%w_]", "") .. "NemUIFF"

local function ResolveStockAlphabetFiles()
    if fontFamilyStockFiles ~= nil then return fontFamilyStockFiles or nil end
    local stock = _G.GameFontNormal
    if type(CreateFontFamily) ~= "function"
        or not stock or type(stock.GetFontObjectForAlphabet) ~= "function" then
        fontFamilyStockFiles = false
        return nil
    end
    local files = {}
    for _, alphabet in ipairs(FONT_FAMILY_ALPHABETS) do
        local member = stock:GetFontObjectForAlphabet(alphabet)
        local file = member and member.GetFont and member:GetFont()
        if type(file) ~= "string" or file == "" then
            fontFamilyStockFiles = false
            return nil
        end
        files[alphabet] = file
    end
    fontFamilyStockFiles = files
    return files
end

local function GetOrCreateFontFamily(path, size, flags)
    if type(path) ~= "string" or path == "" then return nil end
    local stockFiles = ResolveStockAlphabetFiles()
    if not stockFiles then return nil end
    local roundedSize = math_max(1, math_floor((tonumber(size) or 12) * 100 + 0.5) / 100)
    local flagStr = type(flags) == "string" and flags or ""
    local bySize = fontFamilyCache[path]
    if not bySize then
        bySize = {}
        fontFamilyCache[path] = bySize
    end
    local byFlags = bySize[roundedSize]
    if not byFlags then
        byFlags = {}
        bySize[roundedSize] = byFlags
    end
    local cached = byFlags[flagStr]
    if cached then return cached end

    local members = {}
    for i, alphabet in ipairs(FONT_FAMILY_ALPHABETS) do
        members[i] = {
            alphabet = alphabet,
            file     = (alphabet == "roman") and path or stockFiles[alphabet],
            height   = roundedSize,
            flags    = flagStr,
        }
    end
    fontFamilySerial = fontFamilySerial + 1
    local ok, family = pcall(CreateFontFamily, fontFamilyPrefix .. fontFamilySerial, members)
    if not ok or not family then return nil end
    byFlags[flagStr] = family
    return family
end

local function ApplyFontWithFallback(fs, path, size, flags)
    if not fs or type(path) ~= "string" or path == "" or not size then return fs end
    local flagStr = type(flags) == "string" and flags or ""
    local family = fs.SetFontObject and GetOrCreateFontFamily(path, size, flagStr) or nil
    if family then
        local current = fs.GetFontObject and fs:GetFontObject()
        if current == family and fs.GetFont and fs:GetFont() == path then return fs end
        local hasColor = type(fs.GetTextColor) == "function" and type(fs.SetTextColor) == "function"
        local r, g, b, a
        if hasColor then r, g, b, a = fs:GetTextColor() end
        local hasShadowC = type(fs.GetShadowColor) == "function" and type(fs.SetShadowColor) == "function"
        local sr, sg, sb, sa
        if hasShadowC then sr, sg, sb, sa = fs:GetShadowColor() end
        local hasShadowO = type(fs.GetShadowOffset) == "function" and type(fs.SetShadowOffset) == "function"
        local sx, sy
        if hasShadowO then sx, sy = fs:GetShadowOffset() end
        local hasJH = type(fs.GetJustifyH) == "function" and type(fs.SetJustifyH) == "function"
        local jh = hasJH and fs:GetJustifyH() or nil
        local hasJV = type(fs.GetJustifyV) == "function" and type(fs.SetJustifyV) == "function"
        local jv = hasJV and fs:GetJustifyV() or nil

        if current == family and GameFontNormal then fs:SetFontObject(GameFontNormal) end
        fs:SetFontObject(family)

        if hasColor and r ~= nil then fs:SetTextColor(r, g, b, a) end
        if hasShadowC and sr ~= nil then fs:SetShadowColor(sr, sg, sb, sa) end
        if hasShadowO and sx ~= nil then fs:SetShadowOffset(sx, sy) end
        if hasJH and jh ~= nil then fs:SetJustifyH(jh) end
        if hasJV and jv ~= nil then fs:SetJustifyV(jv) end

        if fs.GetObjectType and fs:GetObjectType() == "FontString"
            and type(fs.GetText) == "function" and type(fs.SetText) == "function" then
            local text = fs:GetText()
            local secret = type(issecretvalue) == "function" and issecretvalue(text)
            if not secret and type(text) == "string" and text ~= "" then
                fs:SetText("")
                fs:SetText(text)
            end
        end
        return fs
    end
    if fs.SetFont then fs:SetFont(path, size, flagStr) end
    return fs
end
UI.ApplyFont = ApplyFontWithFallback

function PanelMixin:Reface(fs, size, flags)
    local path = self.uiFontPath
    if not path or not fs then return fs end
    local _, sz, fl = fs:GetFont()
    local targetSize = size or sz
    if targetSize then
        ApplyFontWithFallback(fs, path, targetSize, flags ~= nil and flags or (fl or ""))
    end
    return fs
end

function PanelMixin:SetSpecBadge(text)
    if not self.specBadge then return end
    self._specBadgeText = text
    if not text or text == "" then
        self.specBadge:Hide()
        return
    end
    local fs = self.specBadge.label
    -- Show before SetText + measurement so live WoW layout returns accurate width (esp. UTF-8 middot)
    self.specBadge:Show()
    if fs.SetWidth then fs:SetWidth(0) end
    fs:SetText(text)
    local uw = fs.GetUnboundedStringWidth and fs:GetUnboundedStringWidth() or 0
    local sw = fs.GetStringWidth and fs:GetStringWidth() or 0
    local textW = math_max(uw, sw)
    if textW <= 0 then textW = 60 end
    -- Left geometry: 8px inset + 8px dot + 6px gap = 22px; symmetric 14px right pad -> +36px total
    local w = math_max(72, math_ceil(textW + 36))
    self.specBadge:SetWidth(w)
end

function PanelMixin:AddQuickToggle(opts)
    if not self.quickCard then return nil end
    local idx = #self._quickRows + 1
    local rowH = 26
    local pad = 7
    local row = CreateFrame("Frame", nil, self.quickCard)
    row:SetHeight(rowH)
    row:SetPoint("TOPLEFT", self.quickCard, "TOPLEFT", pad, -pad - (idx - 1) * (rowH + 2))
    row:SetPoint("TOPRIGHT", self.quickCard, "TOPRIGHT", -pad, -pad - (idx - 1) * (rowH + 2))

    local sw = self:ToggleSwitch(row, {
        width   = 28,
        height  = 15,
        get     = opts.get,
        set     = opts.set,
        tooltip = opts.tooltip,
    })
    sw:SetPoint("RIGHT", row, "RIGHT", 0, 0)

    local lbl = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    lbl:SetPoint("LEFT", row, "LEFT", 0, 0)
    lbl:SetPoint("RIGHT", sw, "LEFT", -6, 0)
    lbl:SetJustifyH("LEFT")
    lbl:SetText(opts.label or "")
    self:Reface(lbl, 11, "")
    lbl:SetTextColor(1, 1, 1, 1)

    self._quickRows[idx] = { row = row, label = lbl, switch = sw }
    self.quickCard:SetHeight(pad * 2 + idx * rowH + (idx - 1) * 2)
    self.quickCard:Show()
    return sw
end

-- ============================================================
-- Tactical HUD Calibration Stage (Live HUD Preview)
-- ============================================================
function PanelMixin:CreateHudPreview(opts)
    if not self.floating or not self.root then return nil end
    opts = opts or {}
    local EXPANDED_H   = opts.height or 96
    local BAR_H        = 28
    local collapseText = opts.collapseText or "Collapse"
    local expandText   = opts.expandText or "Expand"
    local steadyText   = opts.steadyText or "Steady Inspect"
    local resumeText   = opts.resumeText or "Resume Pulse"
    local defaultCollapsedTabs = opts.defaultCollapsedTabs or {}

    local shell = CreateFrame("Frame", nil, self.root,
        BackdropTemplateMixin and "BackdropTemplate" or nil)
    shell:SetHeight(EXPANDED_H)
    shell:SetPoint("TOPLEFT", self.titleBar, "BOTTOMLEFT", 0, 0)
    shell:SetPoint("TOPRIGHT", self.titleBar, "BOTTOMRIGHT", 0, 0)
    ApplyFlatBackdrop(shell, PALETTE.BG_HUD_STRIP, 0, 0, 0, 0)

    local div = shell:CreateTexture(nil, "ARTWORK")
    div:SetHeight(1)
    div:SetPoint("BOTTOMLEFT", shell, "BOTTOMLEFT", 0, 0)
    div:SetPoint("BOTTOMRIGHT", shell, "BOTTOMRIGHT", 0, 0)
    div:SetColorTexture(PALETTE.BORDER_NEUTRAL[1], PALETTE.BORDER_NEUTRAL[2],
        PALETTE.BORDER_NEUTRAL[3], PALETTE.BORDER_NEUTRAL[4])

    local bar = CreateFrame("Frame", nil, shell)
    bar:SetHeight(BAR_H)
    bar:SetPoint("TOPLEFT", shell, "TOPLEFT", 0, 0)
    bar:SetPoint("TOPRIGHT", shell, "TOPRIGHT", 0, 0)

    -- H2: Live class-colored 8x8 hex status micro-glyph (nem-hex-dot.tga)
    local dot = bar:CreateTexture(nil, "ARTWORK")
    dot:SetSize(8, 8)
    dot:SetPoint("LEFT", bar, "LEFT", 11, 0)
    if dot.SetTexture then dot:SetTexture(HEX_DOT_TEXTURE) end
    DisablePixelSnap(dot)
    local function PaintDot(r, g, b)
        local lr, lg, lb = UI.ComputeLightColor(r, g, b)
        if dot.SetVertexColor then dot:SetVertexColor(lr, lg, lb, 1) end
    end
    self:TrackColor(PaintDot)
    PaintDot(self.theme())

    local summaryFS = bar:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    summaryFS:SetPoint("LEFT", dot, "RIGHT", 7, 0)
    self:Reface(summaryFS, 11, "")
    summaryFS:SetTextColor(PALETTE.TEXT_SECONDARY[1], PALETTE.TEXT_SECONDARY[2], PALETTE.TEXT_SECONDARY[3], 1)

    local foldBtn = self:FlatButton(bar, {
        text     = collapseText,
        width    = 72,
        height   = 20,
        fontSize = 10,
    })
    foldBtn:SetPoint("RIGHT", bar, "RIGHT", -10, 0)

    local steadyBtn = self:FlatButton(bar, {
        text     = steadyText,
        width    = 98,
        height   = 20,
        fontSize = 10,
    })
    steadyBtn:SetPoint("RIGHT", foldBtn, "LEFT", -6, 0)

    local anchorFS = bar:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    anchorFS:SetPoint("RIGHT", steadyBtn, "LEFT", -10, 0)
    self:Reface(anchorFS, 10, "")
    anchorFS:SetTextColor(PALETTE.TEXT_MUTED[1], PALETTE.TEXT_MUTED[2], PALETTE.TEXT_MUTED[3], 1)

    -- Recessed S-1 calibration stage (nem-well.tga) with crosshairs and lifted 0.32 corner viewfinder brackets (M8)
    local stage = CreateFrame("Frame", nil, shell,
        BackdropTemplateMixin and "BackdropTemplate" or nil)
    stage:SetPoint("TOPLEFT", bar, "BOTTOMLEFT", 10, 0)
    stage:SetPoint("BOTTOMRIGHT", shell, "BOTTOMRIGHT", -10, 6)
    ApplyFlatBackdrop(stage, { 0, 0, 0, 0 }, 0, 0, 0, 0)
    UI.ApplyRecessedWell(stage)

    -- R4-8: Gapped center calibration crosshair ticks (10px top/bottom vertical ticks + 16px side ticks — zero line behind HUD text)
    local crossVTop = stage:CreateTexture(nil, "ARTWORK", nil, 0)
    crossVTop:SetSize(1, 10)
    crossVTop:SetPoint("TOP", stage, "TOP", 0, -1)
    crossVTop:SetColorTexture(1, 1, 1, 0.065)

    local crossVBottom = stage:CreateTexture(nil, "ARTWORK", nil, 0)
    crossVBottom:SetSize(1, 10)
    crossVBottom:SetPoint("BOTTOM", stage, "BOTTOM", 0, 1)
    crossVBottom:SetColorTexture(1, 1, 1, 0.065)

    local crossHLeft = stage:CreateTexture(nil, "ARTWORK", nil, 0)
    crossHLeft:SetSize(16, 1)
    crossHLeft:SetPoint("LEFT", stage, "LEFT", 1, 0)
    crossHLeft:SetColorTexture(1, 1, 1, 0.055)

    local crossHRight = stage:CreateTexture(nil, "ARTWORK", nil, 0)
    crossHRight:SetSize(16, 1)
    crossHRight:SetPoint("RIGHT", stage, "RIGHT", -1, 0)
    crossHRight:SetColorTexture(1, 1, 1, 0.055)

    -- Four 10x10 1px corner viewfinder brackets
    local bracketTexes = {}
    local function AddBracket(pt, ox, oy)
        local hBar = stage:CreateTexture(nil, "ARTWORK", nil, 1)
        hBar:SetSize(10, 1)
        hBar:SetPoint(pt, stage, pt, ox, oy)
        local vBar = stage:CreateTexture(nil, "ARTWORK", nil, 1)
        vBar:SetSize(1, 10)
        vBar:SetPoint(pt, stage, pt, ox, oy)
        bracketTexes[#bracketTexes + 1] = hBar
        bracketTexes[#bracketTexes + 1] = vBar
    end
    AddBracket("TOPLEFT", 6, -6)
    AddBracket("TOPRIGHT", -6, -6)
    AddBracket("BOTTOMLEFT", 6, 6)
    AddBracket("BOTTOMRIGHT", -6, 6)

    local hudBox = CreateFrame("Frame", nil, stage,
        BackdropTemplateMixin and "BackdropTemplate" or nil)
    hudBox:SetSize(560, math_max(44, EXPANDED_H - BAR_H - 10))
    hudBox:SetPoint("CENTER", stage, "CENTER", 0, 0)
    ApplyFlatBackdrop(hudBox, { 0, 0, 0, 0 }, 0, 0, 0, 0)

    local animFrame = CreateFrame("Frame", nil, hudBox)
    animFrame:SetAllPoints(hudBox)
    local ag = animFrame:CreateAnimationGroup()
    ag:SetLooping("REPEAT")
    local a1 = ag:CreateAnimation("Alpha")
    a1:SetFromAlpha(1); a1:SetToAlpha(0.45); a1:SetDuration(0.45); a1:SetOrder(1)
    local a2 = ag:CreateAnimation("Alpha")
    a2:SetFromAlpha(0.45); a2:SetToAlpha(1); a2:SetDuration(0.45); a2:SetOrder(2)

    local lines = {}
    for i = 1, 3 do
        local fs = animFrame:CreateFontString(nil, "OVERLAY", "GameFontNormalHuge")
        fs:SetJustifyH("CENTER")
        fs:SetShadowOffset(2, -2)
        fs:Hide()
        lines[i] = fs
    end

    local unlockedState = false
    local function PaintStageAccents(r, g, b)
        local t = UI.ComputeAccentTiers(r, g, b)
        PaintDot(r, g, b)
        local ba = t.reticleA
        for _, bt in ipairs(bracketTexes) do
            bt:SetColorTexture(t.lr, t.lg, t.lb, ba)
        end
        if hudBox.SetBackdropColor then
            if unlockedState then
                hudBox:SetBackdropColor(0.05, 0.06, 0.09, 0.65)
                hudBox:SetBackdropBorderColor(t.lr, t.lg, t.lb, t.strokeAlpha)
            else
                hudBox:SetBackdropColor(0, 0, 0, 0)
                hudBox:SetBackdropBorderColor(0, 0, 0, 0)
            end
        end
    end
    self:TrackColor(PaintStageAccents)
    PaintStageAccents(self.theme())

    local collapsed = false
    local steadyInspect = false
    local tabCollapsePref = {}
    local lastState = nil

    local function SyncPulse()
        if not lastState then return end
        local count = math_min(3, #(lastState.lines or {}))
        if lastState.flash and count > 0 and not steadyInspect then
            local style = lastState.flashStyle or "pulse"
            -- Preview pulse floors at 0.45 for comfortable inspection; live HUD stays at 0.15
            local toAlpha = style == "fade" and 0.60 or 0.45
            local dur = style == "fade" and 0.80 or 0.45
            if ag:IsPlaying() then ag:Stop() end
            a1:SetFromAlpha(1); a1:SetToAlpha(toAlpha); a1:SetDuration(dur)
            a2:SetFromAlpha(toAlpha); a2:SetToAlpha(1); a2:SetDuration(dur)
            ag:Play()
        else
            if ag:IsPlaying() then ag:Stop() end
            animFrame:SetAlpha(1)
        end
    end

    local function ApplyCollapse()
        stage:SetShown(not collapsed)
        steadyBtn:SetShown(not collapsed)
        shell:SetHeight(collapsed and BAR_H or EXPANDED_H)
        foldBtn:SetText(collapsed and expandText or collapseText)
        anchorFS:ClearAllPoints()
        if collapsed then
            anchorFS:SetPoint("RIGHT", foldBtn, "LEFT", -10, 0)
        else
            anchorFS:SetPoint("RIGHT", steadyBtn, "LEFT", -10, 0)
        end
    end

    foldBtn:SetScript("OnClick", function()
        collapsed = not collapsed
        if self.activeTab then tabCollapsePref[self.activeTab] = collapsed end
        ApplyCollapse()
        if opts.onToggleCollapse then opts.onToggleCollapse(collapsed) end
    end)

    steadyBtn:SetScript("OnClick", function()
        steadyInspect = not steadyInspect
        steadyBtn:SetText(steadyInspect and resumeText or steadyText)
        steadyBtn:SetVariant(steadyInspect and "primary" or "default")
        SyncPulse()
    end)

    -- Re-anchor body below the preview strip
    self.body:ClearAllPoints()
    self.body:SetPoint("TOPLEFT", shell, "BOTTOMLEFT", 0, 0)
    self.body:SetPoint("BOTTOMRIGHT", self.footerBar, "TOPRIGHT", 0, 0)

    local preview = {
        frame        = shell,
        stage        = stage,
        statusDot    = dot,
        brackets     = bracketTexes,
        crossVTop    = crossVTop,
        crossVBottom = crossVBottom,
        crossHLeft   = crossHLeft,
        crossHRight  = crossHRight,
        hudBox       = hudBox,
        animFrame    = animFrame,
        flashGroup   = ag,
        lines        = lines,
        foldBtn      = foldBtn,
        steadyBtn    = steadyBtn,
    }
    function preview:SetCollapsed(v)
        collapsed = v and true or false
        ApplyCollapse()
    end
    function preview:IsCollapsed() return collapsed end
    function preview:SetSteadyInspect(v)
        steadyInspect = v and true or false
        steadyBtn:SetText(steadyInspect and resumeText or steadyText)
        steadyBtn:SetVariant(steadyInspect and "primary" or "default")
        SyncPulse()
    end
    function preview:IsSteadyInspect() return steadyInspect end
    function preview:SetTabAutoCollapse(map)
        defaultCollapsedTabs = map or {}
    end
    function preview:_onTabSelected(index)
        local target
        if tabCollapsePref[index] ~= nil then
            target = tabCollapsePref[index]
        else
            target = defaultCollapsedTabs[index] and true or false
        end
        if target ~= collapsed then
            collapsed = target
            ApplyCollapse()
        end
    end
    function preview:SetSummary(txt) summaryFS:SetText(txt or "") end
    function preview:SetAnchorText(txt) anchorFS:SetText(txt or "") end
    function preview:Update(state)
        if not state then return end
        lastState = state
        if state.summary ~= nil then summaryFS:SetText(state.summary) end
        if state.anchorText ~= nil then anchorFS:SetText(state.anchorText) end
        unlockedState = state.unlocked and true or false
        local tr, tg, tb = 1, 1, 1
        if self.theme then tr, tg, tb = self.theme() end
        PaintStageAccents(tr, tg, tb)

        local items = state.lines or {}
        local count = math_min(3, #items)
        local rawSize = state.fontSize or 25
        local previewSize = math_max(11, math_min(24, rawSize))
        if count >= 3 then previewSize = math_min(previewSize, 16)
        elseif count == 2 then previewSize = math_min(previewSize, 20) end
        local lineStep = previewSize + 3
        local totalH = count > 0 and ((count - 1) * lineStep) or 0

        for i = 1, 3 do
            local fs = lines[i]
            local item = items[i]
            if item and i <= count then
                if state.fontPath then
                    ApplyFontWithFallback(fs, state.fontPath, previewSize, state.fontFlags or "OUTLINE")
                end
                local c = item.color or PALETTE.TEXT_LABEL
                fs:SetTextColor(c.r or c[1] or 1, c.g or c[2] or 1, c.b or c[3] or 1, 1)
                fs:SetText(item.text or "")
                fs:ClearAllPoints()
                local yOff = (totalH / 2) - (i - 1) * lineStep
                fs:SetPoint("CENTER", animFrame, "CENTER", 0, yOff)
                fs:Show()
            else
                fs:Hide()
            end
        end

        SyncPulse()
    end
    preview.theme = self.theme
    self.preview = preview
    return preview
end

function PanelMixin:SetWatermarkVisible(visible)
    if visible == nil then
        self._watermarkOverride = nil
        self:UpdateWatermarkOcclusion()
        return
    end
    self._watermarkOverride = visible and true or false
    if self.watermarkShadowTex then self.watermarkShadowTex:SetShown(self._watermarkOverride) end
    if self.watermarkRimTex then self.watermarkRimTex:SetShown(self._watermarkOverride) end
end

-- O1 Always-On Watermark: keep laser-etched emblem visible in BACKGROUND behind 100% opaque S2 cards so it smoothly
-- uncovers on taller resizes (respecting explicit SetWatermarkVisible(false) only when a caller opts out).
function PanelMixin:UpdateWatermarkOcclusion()
    if not self.watermarkRimTex and not self.watermarkShadowTex then return end
    local show = (self._watermarkOverride ~= false)
    if self.watermarkShadowTex then self.watermarkShadowTex:SetShown(show) end
    if self.watermarkRimTex then self.watermarkRimTex:SetShown(show) end
end

function PanelMixin:RefreshTheme()
    local r, g, b = self.theme()
    local t = UI.ComputeAccentTiers(r, g, b)
    for _, e in ipairs(self._fs) do
        if e.setColor then
            e.setColor(r, g, b)
        elseif e.accentText then
            e.fs:SetTextColor(t.accentText[1], t.accentText[2], t.accentText[3], e.alpha or 1)
        else
            e.fs:SetTextColor(r, g, b, e.alpha or 1)
        end
    end
    for _, box in ipairs(self._boxes) do
        if box.SetBackdropBorderColor then
            box:SetBackdropBorderColor(r, g, b, t.strokeAlpha * 0.5)
        end
    end
end

-- ============================================================
-- Scroll (Quiet 6px auto-hiding track, 4px neutral->accent thumb, 16px top & 20px bottom fades)
-- ============================================================
local function MakeScroll(P, parent)
    local SB_W = P.floating and 6 or 4
    local THUMB_W = 4

    local viewport = CreateFrame("Frame", nil, parent)
    viewport:SetClipsChildren(true)

    local content = CreateFrame("Frame", nil, viewport)
    content:SetWidth(1)
    content:SetHeight(1)
    content:SetPoint("TOPLEFT", viewport, "TOPLEFT", 0, 0)
    local offset = 0

    local topFadeFrame, fadeFrame
    if P.floating then
        local c = PALETTE.BG_CANVAS
        -- M7: dynamic 16px top scroll-fade (shown when scrollOffset > 2, hidden at <= 2)
        topFadeFrame = CreateFrame("Frame", nil, parent)
        topFadeFrame:SetHeight(16)
        topFadeFrame:SetPoint("TOPLEFT", viewport, "TOPLEFT", 0, 0)
        topFadeFrame:SetPoint("TOPRIGHT", viewport, "TOPRIGHT", 0, 0)
        topFadeFrame:SetFrameLevel((viewport:GetFrameLevel() or 0) + 8)
        topFadeFrame:EnableMouse(false)
        local topFadeTex = topFadeFrame:CreateTexture(nil, "OVERLAY")
        topFadeTex:SetAllPoints(true)
        SetGradientSafe(topFadeTex, "VERTICAL", c[1], c[2], c[3], 0, c[1], c[2], c[3], 0.96)
        topFadeFrame:Hide()

        -- R4-5: Strengthen bottom scroll-fade to 32px on all ScrollFrame lists
        fadeFrame = CreateFrame("Frame", nil, parent)
        fadeFrame:SetHeight(32)
        fadeFrame:SetPoint("BOTTOMLEFT", viewport, "BOTTOMLEFT", 0, 0)
        fadeFrame:SetPoint("BOTTOMRIGHT", viewport, "BOTTOMRIGHT", 0, 0)
        fadeFrame:SetFrameLevel((viewport:GetFrameLevel() or 0) + 8)
        fadeFrame:EnableMouse(false)
        local fadeTex = fadeFrame:CreateTexture(nil, "OVERLAY")
        fadeTex:SetAllPoints(true)
        SetGradientSafe(fadeTex, "VERTICAL", c[1], c[2], c[3], 0.96, c[1], c[2], c[3], 0)
        fadeFrame:Hide()
    end

    local function UpdateFade(o, maxScroll)
        if topFadeFrame then
            topFadeFrame:SetShown(maxScroll > 2 and o > 2)
        end
        if fadeFrame then
            fadeFrame:SetShown(maxScroll > 2 and o < maxScroll - 2)
        end
    end

    local function ApplyScroll(o)
        local maxScroll = math_max(0, content:GetHeight() - viewport:GetHeight())
        o = math_max(0, math_min(o, maxScroll))
        offset = o
        content:SetPoint("TOPLEFT", viewport, "TOPLEFT", 0, offset)
        UpdateFade(offset, maxScroll)
        return offset, maxScroll
    end

    local UpdateBar
    viewport:SetScript("OnSizeChanged", function(_, w)
        if w and w > 0 then content:SetWidth(w) end
        ApplyScroll(offset)
        if UpdateBar then UpdateBar() end
    end)

    local sbBar = CreateFrame("Frame", nil, parent)
    sbBar:SetWidth(SB_W)
    sbBar:SetPoint("TOPRIGHT",    viewport, "TOPRIGHT",     SB_W + 4, 4)
    sbBar:SetPoint("BOTTOMRIGHT", viewport, "BOTTOMRIGHT",  SB_W + 4, 0)
    sbBar:SetFrameLevel((parent:GetFrameLevel() or 0) + 10)
    -- M8: hidden by default until scrollRange > 0
    sbBar:Hide()

    local rail = sbBar:CreateTexture(nil, "BACKGROUND")
    rail:SetAllPoints(true)
    if P.floating then
        rail:SetColorTexture(PALETTE.SCROLL_TRACK[1], PALETTE.SCROLL_TRACK[2],
            PALETTE.SCROLL_TRACK[3], PALETTE.SCROLL_TRACK[4])
    else
        rail:SetColorTexture(0.22, 0.22, 0.22, 0.85)
    end

    local thumb = CreateFrame("Button", nil, sbBar)
    thumb:SetWidth(THUMB_W)
    thumb:SetHeight(40)
    thumb:SetPoint("TOP", sbBar, "TOP", 0, 0)
    thumb:Hide()

    local thumbTex = thumb:CreateTexture(nil, "ARTWORK")
    thumbTex:SetAllPoints(true)

    local thumbHovered, thumbDragging = false, false
    local function PaintThumb(r, g, b)
        if P.floating then
            if thumbHovered or thumbDragging then
                local t = UI.ComputeAccentTiers(r, g, b)
                thumbTex:SetColorTexture(t.lr, t.lg, t.lb, math_max(0.78, t.strokeAlpha))
            else
                thumbTex:SetColorTexture(PALETTE.SCROLL_THUMB[1], PALETTE.SCROLL_THUMB[2],
                    PALETTE.SCROLL_THUMB[3], PALETTE.SCROLL_THUMB[4])
            end
        else
            thumbTex:SetColorTexture(r, g, b, 0.85)
        end
    end
    P:TrackColor(PaintThumb)
    PaintThumb(P.theme())

    thumb:SetScript("OnEnter", function()
        thumbHovered = true
        PaintThumb(P.theme())
    end)
    thumb:SetScript("OnLeave", function()
        thumbHovered = false
        PaintThumb(P.theme())
    end)

    function UpdateBar()
        local viewH = viewport:GetHeight()
        local childH = content:GetHeight()
        if not viewH or viewH <= 0 then
            sbBar:Hide()
            thumb:Hide()
            UpdateFade(0, 0)
            return
        end
        local maxScroll = math_max(0, childH - viewH)
        UpdateFade(offset, maxScroll)
        if maxScroll <= 0 then
            sbBar:Hide()
            thumb:Hide()
            return
        end
        sbBar:Show()
        thumb:Show()
        local trackH = sbBar:GetHeight()
        local thumbH = math_floor(math_max(20, trackH * (viewH / childH)) + 0.5)
        thumb:SetHeight(thumbH)
        local travel = trackH - thumbH
        local pos = travel > 0 and (offset / maxScroll) * travel or 0
        thumb:ClearAllPoints()
        thumb:SetPoint("TOP", sbBar, "TOP", 0, -math_floor(pos + 0.5))
    end

    local dragStartY, dragStartOffset
    thumb:RegisterForDrag("LeftButton")
    thumb:SetScript("OnDragStart", function()
        thumbDragging = true
        PaintThumb(P.theme())
        dragStartY = select(2, GetCursorPosition()) / UIParent:GetEffectiveScale()
        dragStartOffset = offset
        thumb:SetScript("OnUpdate", function()
            local curY = select(2, GetCursorPosition()) / UIParent:GetEffectiveScale()
            local delta = dragStartY - curY
            local trackH = sbBar:GetHeight()
            local thumbH = thumb:GetHeight()
            local maxScroll = math_max(0, content:GetHeight() - viewport:GetHeight())
            local travel = trackH - thumbH
            if travel > 0 then
                ApplyScroll(dragStartOffset + delta * (maxScroll / travel))
                UpdateBar()
            end
        end)
    end)
    thumb:SetScript("OnDragStop", function()
        thumbDragging = false
        thumb:SetScript("OnUpdate", nil)
        PaintThumb(P.theme())
    end)

    viewport:EnableMouseWheel(true)
    viewport:SetScript("OnMouseWheel", function(_, d)
        ApplyScroll(offset - d * 40)
        UpdateBar()
    end)

    return {
        viewport = viewport,
        content  = content,
        sbBar    = sbBar,
        thumb    = thumb,
        topFade  = topFadeFrame,
        fade     = fadeFrame,
        UpdateBar = UpdateBar,
        GetScrollOffset = function() return offset end,
        SetScrollOffset = function(_, o)
            ApplyScroll(o or 0)
            UpdateBar()
        end,
        SetContentHeight = function(_, h, preserveOffset)
            content:SetHeight(math_max(1, h or 1))
            ApplyScroll(preserveOffset and offset or 0)
            UpdateBar()
            if P.UpdateWatermarkOcclusion then P:UpdateWatermarkOcclusion() end
            C_Timer.After(0.05, function()
                UpdateBar()
                if P.UpdateWatermarkOcclusion then P:UpdateWatermarkOcclusion() end
            end)
        end,
    }
end

function PanelMixin:CreateScrollArea(parent)
    local scroll = MakeScroll(self, parent)
    scroll.viewport:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, 0)
    scroll.viewport:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", -12, 0)
    return scroll
end

-- ============================================================
-- Tabs
-- ============================================================
function PanelMixin:SelectTab(index)
    if self._closeDropdownMenu then self._closeDropdownMenu() end
    local r, g, b = self.theme()
    local t = UI.ComputeAccentTiers(r, g, b)
    for i, tab in ipairs(self.tabs) do
        local sel = (i == index)
        tab.container:SetShown(sel)
        if self.floating then
            if tab.activeBar then
                tab.activeBar:SetShown(sel)
                if sel then tab.activeBar:SetColorTexture(t.lr, t.lg, t.lb, 1) end
            end
            if tab.activePlate then tab.activePlate:SetShown(sel) end
            if tab.activeFill then
                tab.activeFill:SetShown(sel)
                if sel then
                    SetGradientSafe(tab.activeFill, "HORIZONTAL",
                        t.r, t.g, t.b, t.tabBleedA,
                        t.r, t.g, t.b, 0)
                    SetAdditiveSafe(tab.activeFill)
                end
            end
            if sel then
                tab.label:SetTextColor(1, 1, 1, 1)
            else
                tab.label:SetTextColor(PALETTE.TEXT_SECONDARY[1], PALETTE.TEXT_SECONDARY[2], PALETTE.TEXT_SECONDARY[3], 1)
            end
        else
            tab.box:SetShown(sel)
            tab.label:SetFontObject(sel and "GameFontHighlight" or "GameFontNormal")
            self:Reface(tab.label)
        end
    end
    self.activeTab = index
    if self.preview and self.preview._onTabSelected then
        self.preview:_onTabSelected(index)
    end
    if self.UpdateWatermarkOcclusion then
        self:UpdateWatermarkOcclusion()
    end
end

function PanelMixin:SetTabBadge(index, text)
    local tab = self.tabs[index]
    if not tab or not tab.badge then return end
    if text == nil or text == "" then
        tab.badge:Hide()
    else
        tab.badge.label:SetText(tostring(text))
        local w = math_max(20, (tab.badge.label:GetStringWidth() or 12) + 10)
        tab.badge:SetWidth(w)
        tab.badge:Show()
    end
end

function PanelMixin:AddTab(label, opts)
    local index = #self.tabs + 1

    if self.floating then
        local container = CreateFrame("Frame", nil, self.mainArea)
        container:SetPoint("TOPLEFT", self.mainArea, "TOPLEFT", 12, -10)
        container:SetPoint("BOTTOMRIGHT", self.mainArea, "BOTTOMRIGHT", -10, 10)
        container:Hide()

        local scroll = MakeScroll(self, container)
        scroll.viewport:SetPoint("TOPLEFT", container, "TOPLEFT", 0, -2)
        scroll.viewport:SetPoint("BOTTOMRIGHT", container, "BOTTOMRIGHT", -12, 2)

        local btn = CreateFrame("Button", nil, self.sidebar)
        btn:SetHeight(30)
        btn:SetPoint("TOPLEFT", self.sidebar, "TOPLEFT", 8, -10 - (index - 1) * 34)
        btn:SetPoint("TOPRIGHT", self.sidebar, "TOPRIGHT", -8, -10 - (index - 1) * 34)

        -- M2: neutral machined S3 plate wash directly on btn (BACKGROUND 0 / BORDER 2 stay strictly
        --     below activeFill ARTWORK 0, activeBar ARTWORK 2, label OVERLAY, hl HIGHLIGHT, badge L+1)
        --     + 3px solid class core + horizontal ADD nem-glow
        local plateFill, plateTex = UI.ApplyMachinedPlate(btn, PALETTE.BG_RAISED)
        if plateFill then plateFill:Hide() end
        if plateTex then plateTex:Hide() end
        local activePlate = {
            fill = plateFill,
            tex  = plateTex,
            SetShown = function(s, v)
                if s.fill then s.fill:SetShown(v) end
                if s.tex then s.tex:SetShown(v) end
            end,
            IsShown = function(s)
                return (s.fill and s.fill:IsShown()) and true or false
            end,
        }

        -- E3: Active sidebar tab 130px horizontal linear-fade class ADD bleed (Clamp(0.045/Y, 0.065, 0.13) -> 0) from 3px bar
        local activeFill = btn:CreateTexture(nil, "ARTWORK", nil, 0)
        activeFill:SetWidth(130)
        activeFill:SetPoint("TOPLEFT", btn, "TOPLEFT", 3, -1)
        activeFill:SetPoint("BOTTOMLEFT", btn, "BOTTOMLEFT", 3, 1)
        SetAdditiveSafe(activeFill)
        DisablePixelSnap(activeFill)
        activeFill:Hide()

        local hl = btn:CreateTexture(nil, "HIGHLIGHT")
        hl:SetAllPoints(true)
        hl:SetColorTexture(1, 1, 1, 0.05)

        local activeBar = btn:CreateTexture(nil, "ARTWORK", nil, 2)
        activeBar:SetWidth(3)
        activeBar:SetPoint("TOPLEFT", btn, "TOPLEFT", 0, 0)
        activeBar:SetPoint("BOTTOMLEFT", btn, "BOTTOMLEFT", 0, 0)
        activeBar:Hide()

        local fs = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        fs:SetPoint("LEFT", btn, "LEFT", 11, 0)
        fs:SetText(label)
        self:Reface(fs, 12, "")
        fs:SetTextColor(PALETTE.TEXT_SECONDARY[1], PALETTE.TEXT_SECONDARY[2], PALETTE.TEXT_SECONDARY[3], 1)

        local badge = CreateFrame("Frame", nil, btn,
            BackdropTemplateMixin and "BackdropTemplate" or nil)
        badge:SetSize(22, 16)
        badge:SetPoint("RIGHT", btn, "RIGHT", -8, 0)
        ApplyFlatBackdrop(badge, { 1, 1, 1, 0.07 }, 0, 0, 0, 0)
        local badgeFS = badge:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        badgeFS:SetPoint("CENTER", 0, 0)
        self:Reface(badgeFS, 10, "")
        badgeFS:SetTextColor(0.84, 0.88, 0.94, 1)
        badge.label = badgeFS
        badge:Hide()

        self:TrackColor(function(r, g, b)
            local t = UI.ComputeAccentTiers(r, g, b)
            activeBar:SetColorTexture(t.lr, t.lg, t.lb, 1)
            if self.activeTab == index then
                SetGradientSafe(activeFill, "HORIZONTAL",
                    t.r, t.g, t.b, t.tabBleedA,
                    t.r, t.g, t.b, 0)
                SetAdditiveSafe(activeFill)
            end
        end)

        local tab = {
            button = btn, label = fs, activeBar = activeBar, activePlate = activePlate, activeFill = activeFill, badge = badge,
            container = container, scroll = scroll, content = scroll.content, index = index,
        }
        self.tabs[index] = tab
        if opts and opts.badge ~= nil then self:SetTabBadge(index, opts.badge) end

        btn:SetScript("OnClick", function() self:SelectTab(index) end)
        if index == 1 then self:SelectTab(1) end

        return scroll.content, tab
    end

    local container = CreateFrame("Frame", nil, self.root)
    container:SetPoint("TOPLEFT",     self.tabBar, "BOTTOMLEFT",  0, -8)
    container:SetPoint("BOTTOMRIGHT", self.root,   "BOTTOMRIGHT", -8, 44)
    container:Hide()

    local scroll = MakeScroll(self, container)
    scroll.viewport:SetPoint("TOPLEFT",     container, "TOPLEFT",      0, 0)
    scroll.viewport:SetPoint("BOTTOMRIGHT", container, "BOTTOMRIGHT", -8, 0)

    local btn = CreateFrame("Button", nil, self.tabBar)
    btn:SetHeight(24)
    local fs = btn:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    fs:SetPoint("CENTER", 0, 1)
    fs:SetText(label)
    self:Reface(fs)
    btn:SetWidth(fs:GetStringWidth() + 28)
    if index == 1 then
        btn:SetPoint("LEFT", self.tabBar, "LEFT", 4, 0)
    else
        btn:SetPoint("LEFT", self.tabs[index - 1].button, "RIGHT", 6, 0)
    end

    local box = CreateFrame("Frame", nil, btn)
    box:SetAllPoints(btn)
    local edges = {}
    for _, p in ipairs({
        { "TOPLEFT", "TOPRIGHT", 1 }, { "BOTTOMLEFT", "BOTTOMRIGHT", 1 },
        { "TOPLEFT", "BOTTOMLEFT", 0 }, { "TOPRIGHT", "BOTTOMRIGHT", 0 },
    }) do
        local t = box:CreateTexture(nil, "ARTWORK")
        if p[3] == 1 then t:SetHeight(1) else t:SetWidth(1) end
        t:SetPoint(p[1], box, p[1], 0, 0)
        t:SetPoint(p[2], box, p[2], 0, 0)
        edges[#edges + 1] = t
    end
    box:Hide()
    self:TrackColor(function(r, g, b)
        for _, t in ipairs(edges) do t:SetColorTexture(r, g, b, 1) end
    end)

    local tab = {
        button = btn, label = fs, box = box,
        container = container, scroll = scroll, content = scroll.content, index = index,
    }
    tab.content = scroll.content
    self.tabs[index] = tab

    btn:SetScript("OnClick", function() self:SelectTab(index) end)
    if index == 1 then self:SelectTab(1) end

    return scroll.content, tab
end

-- ============================================================
-- Shared Flat Dropdown Popover Menu (Zero Legacy Blizzard Chrome)
-- ============================================================
local function EnsureDropdownMenu(P)
    if P._ddMenu then return P._ddMenu end

    local dismiss = CreateFrame("Button", nil, UIParent)
    dismiss:SetAllPoints(UIParent)
    dismiss:SetFrameStrata("TOOLTIP")
    dismiss:SetFrameLevel(1)
    dismiss:EnableMouse(true)
    dismiss:Hide()

    local menuName = tostring(ADDON_NAME or "Nem") .. "NemFrameworkDropdownMenu"
    local menu = CreateFrame("Frame", menuName, UIParent,
        BackdropTemplateMixin and "BackdropTemplate" or nil)
    menu:SetFrameStrata("TOOLTIP")
    menu:SetFrameLevel(10)
    menu:SetClampedToScreen(true)
    menu:EnableMouse(true)
    menu:Hide()
    ApplyFlatBackdrop(menu, { 0, 0, 0, 0 }, 1, 1, 1, 0.20)
    UI.ApplyMachinedPlate(menu, PALETTE.BG_RAISED)
    AttachDropShadow(menu, 12)
    RegisterSpecialFrame(menuName)

    local viewport = CreateFrame("Frame", nil, menu)
    viewport:SetPoint("TOPLEFT", menu, "TOPLEFT", 2, -2)
    viewport:SetPoint("BOTTOMRIGHT", menu, "BOTTOMRIGHT", -2, 2)
    viewport:SetClipsChildren(true)

    local list = CreateFrame("Frame", nil, viewport)
    list:SetPoint("TOPLEFT", viewport, "TOPLEFT", 0, 0)
    list:SetWidth(200)
    list:SetHeight(1)

    local sbTrack = CreateFrame("Frame", nil, menu)
    sbTrack:SetWidth(4)
    sbTrack:SetPoint("TOPRIGHT", menu, "TOPRIGHT", -3, -4)
    sbTrack:SetPoint("BOTTOMRIGHT", menu, "BOTTOMRIGHT", -3, 4)
    local sbRail = sbTrack:CreateTexture(nil, "BACKGROUND")
    sbRail:SetAllPoints(true)
    sbRail:SetColorTexture(0, 0, 0, 0.30)
    local sbThumb = sbTrack:CreateTexture(nil, "ARTWORK")
    sbThumb:SetWidth(4)
    sbThumb:SetHeight(24)
    sbThumb:SetPoint("TOP", sbTrack, "TOP", 0, 0)
    sbThumb:SetColorTexture(PALETTE.SCROLL_THUMB[1], PALETTE.SCROLL_THUMB[2], PALETTE.SCROLL_THUMB[3], 0.55)
    sbTrack:Hide()

    local rowPool = {}
    local activeOwner = nil
    local scrollOffset = 0
    local maxScroll = 0
    local ROW_H = 22
    local HDR_H = 20
    local MAX_VISIBLE_H = 220

    local function UpdateMenuScroll(o)
        o = Clamp(o, 0, maxScroll)
        scrollOffset = o
        list:SetPoint("TOPLEFT", viewport, "TOPLEFT", 0, scrollOffset)
        if maxScroll > 0 then
            sbTrack:Show()
            local trackH = sbTrack:GetHeight()
            local viewH = viewport:GetHeight()
            local totalH = list:GetHeight()
            local th = math_floor(math_max(18, trackH * (viewH / math_max(1, totalH))) + 0.5)
            sbThumb:SetHeight(th)
            local travel = trackH - th
            local pos = travel > 0 and (scrollOffset / maxScroll) * travel or 0
            sbThumb:ClearAllPoints()
            sbThumb:SetPoint("TOP", sbTrack, "TOP", 0, -math_floor(pos + 0.5))
        else
            sbTrack:Hide()
        end
    end

    viewport:EnableMouseWheel(true)
    viewport:SetScript("OnMouseWheel", function(_, d)
        if maxScroll <= 0 then return end
        UpdateMenuScroll(scrollOffset - d * (ROW_H * 2))
    end)

    local function CloseMenu()
        local prev = activeOwner
        activeOwner = nil
        menu:Hide()
        dismiss:Hide()
        if prev and prev._setOpen then prev._setOpen(false) end
    end

    dismiss:SetScript("OnClick", CloseMenu)
    dismiss:SetScript("OnMouseDown", CloseMenu)
    menu:SetScript("OnHide", function()
        dismiss:Hide()
        if activeOwner then
            local prev = activeOwner
            activeOwner = nil
            if prev._setOpen then prev._setOpen(false) end
        end
    end)

    local function GetRow(idx)
        local row = rowPool[idx]
        if row then return row end
        row = CreateFrame("Button", nil, list)
        row:SetHeight(ROW_H)
        local activeBg = row:CreateTexture(nil, "BACKGROUND")
        activeBg:SetAllPoints(true)
        activeBg:Hide()
        local activeBar = row:CreateTexture(nil, "ARTWORK")
        activeBar:SetWidth(2)
        activeBar:SetPoint("TOPLEFT", row, "TOPLEFT", 0, 0)
        activeBar:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 0, 0)
        activeBar:Hide()
        local hl = row:CreateTexture(nil, "HIGHLIGHT")
        hl:SetAllPoints(true)
        hl:SetColorTexture(1, 1, 1, 0.06)
        local div = row:CreateTexture(nil, "ARTWORK")
        div:SetHeight(1)
        div:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 8, 0)
        div:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", -8, 0)
        div:SetColorTexture(1, 1, 1, 0.06)
        div:Hide()
        local fs = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        fs:SetPoint("LEFT", row, "LEFT", 10, 0)
        fs:SetPoint("RIGHT", row, "RIGHT", -10, 0)
        fs:SetJustifyH("LEFT")
        if fs.SetWordWrap then fs:SetWordWrap(false) end
        if fs.SetMaxLines then fs:SetMaxLines(1) end
        P:Reface(fs, 11.5, "")
        row.activeBg  = activeBg
        row.activeBar = activeBar
        row.hl        = hl
        row.div       = div
        row.label     = fs
        rowPool[idx] = row
        return row
    end

    local ddCtrl = {}
    ddCtrl.Close = CloseMenu
    ddCtrl.OpenFor = function(owner, items, curVal, onPick, minW)
        if activeOwner == owner and menu:IsShown() then
            CloseMenu()
            return
        end
        if activeOwner and activeOwner ~= owner and activeOwner._setOpen then
            activeOwner._setOpen(false)
        end
        activeOwner = owner
        if owner._setOpen then owner._setOpen(true) end

        local r, g, b = P.theme()
        local tiers = UI.ComputeAccentTiers(r, g, b)
        if menu.SetBackdropBorderColor then
            menu:SetBackdropBorderColor(tiers.lr, tiers.lg, tiers.lb, tiers.strokeAlpha * 0.85)
        end

        local listItems = items or {}
        local y = 0
        local maxTextW = 0

        for i = 1, #listItems do
            local entry = listItems[i]
            local row = GetRow(i)
            local isHeader = type(entry) == "table" and entry.header and true or false
            local labelText = type(entry) == "table" and (entry.text or tostring(entry.value or "")) or tostring(entry)
            local val = type(entry) == "table" and entry.value or entry
            local h = isHeader and HDR_H or ROW_H

            row:SetHeight(h)
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", list, "TOPLEFT", 0, -y)
            row:SetPoint("TOPRIGHT", list, "TOPRIGHT", 0, -y)

            if isHeader then
                row:EnableMouse(false)
                row.activeBg:Hide()
                row.activeBar:Hide()
                row.hl:Hide()
                row.div:Show()
                P:Reface(row.label, 10, "")
                row.label:SetText(string_upper(labelText))
                row.label:SetTextColor(PALETTE.TEXT_SECONDARY[1], PALETTE.TEXT_SECONDARY[2], PALETTE.TEXT_SECONDARY[3], 1)
                row:SetScript("OnClick", nil)
            else
                row:EnableMouse(true)
                row.hl:Show()
                row.div:Hide()
                if type(entry) == "table" and entry.font then
                    ApplyFontWithFallback(row.label, entry.font, 12, "")
                else
                    P:Reface(row.label, 11.5, "")
                end
                row.label:SetText(labelText)
                local isActive = (curVal ~= nil and val == curVal)
                if isActive then
                    row.activeBg:SetColorTexture(PALETTE.BG_RAISED_HOV[1], PALETTE.BG_RAISED_HOV[2], PALETTE.BG_RAISED_HOV[3], 0.90)
                    row.activeBg:Show()
                    row.activeBar:SetColorTexture(tiers.lr, tiers.lg, tiers.lb, 1)
                    row.activeBar:Show()
                    row.label:SetTextColor(1, 1, 1, 1)
                else
                    row.activeBg:Hide()
                    row.activeBar:Hide()
                    row.label:SetTextColor(0.90, 0.93, 0.97, 1)
                end
                local pickVal, pickText = val, labelText
                row:SetScript("OnClick", function()
                    CloseMenu()
                    if onPick then onPick(pickVal, pickText) end
                end)
            end
            local sw = row.label.GetStringWidth and row.label:GetStringWidth() or 0
            if sw > maxTextW then maxTextW = sw end
            row:Show()
            y = y + h
        end

        for i = #listItems + 1, #rowPool do
            rowPool[i]:Hide()
        end

        local totalH = math_max(ROW_H, y)
        local scrollable = totalH > MAX_VISIBLE_H
        local viewH = scrollable and MAX_VISIBLE_H or totalH
        local menuW = Clamp(math_max(minW or 140, maxTextW + (scrollable and 36 or 24)), minW or 140, 360)

        menu:SetSize(menuW, viewH + 4)
        viewport:ClearAllPoints()
        viewport:SetPoint("TOPLEFT", menu, "TOPLEFT", 2, -2)
        viewport:SetPoint("BOTTOMRIGHT", menu, "BOTTOMRIGHT", scrollable and -9 or -2, 2)
        list:SetWidth(menuW - (scrollable and 11 or 4))
        list:SetHeight(totalH)

        maxScroll = math_max(0, totalH - viewH)
        UpdateMenuScroll(0)

        -- Anchor below owner, flipping upward if near bottom of screen
        menu:ClearAllPoints()
        local ownerBottom = owner.GetBottom and owner:GetBottom() or 300
        if ownerBottom and ownerBottom < (viewH + 24) then
            menu:SetPoint("BOTTOMLEFT", owner, "TOPLEFT", 0, 2)
        else
            menu:SetPoint("TOPLEFT", owner, "BOTTOMLEFT", 0, -2)
        end

        dismiss:Show()
        menu:Show()
    end

    P._ddMenu = ddCtrl
    P._closeDropdownMenu = CloseMenu
    return ddCtrl
end

function PanelMixin:FlatDropdown(parent, opts)
    opts = opts or {}
    local w = opts.width or 220
    local h = opts.height or 24

    local btn = CreateFrame("Button", opts.name, parent,
        BackdropTemplateMixin and "BackdropTemplate" or nil)
    btn:SetSize(w, h)
    ApplyFlatBackdrop(btn, { 0, 0, 0, 0 }, PALETTE.BORDER_INPUT[1],
        PALETTE.BORDER_INPUT[2], PALETTE.BORDER_INPUT[3], PALETTE.BORDER_INPUT[4])
    UI.ApplyRecessedWell(btn)

    local chev = self:KitIcon(btn, "chevron-down", 11, "OVERLAY")
    chev:SetPoint("RIGHT", btn, "RIGHT", -8, 0)
    chev:SetVertexColor(PALETTE.TEXT_SECONDARY[1], PALETTE.TEXT_SECONDARY[2], PALETTE.TEXT_SECONDARY[3], 1)

    local fs = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    fs:SetPoint("LEFT", btn, "LEFT", 8, 0)
    fs:SetPoint("RIGHT", chev, "LEFT", -6, 0)
    fs:SetJustifyH("LEFT")
    if fs.SetWordWrap then fs:SetWordWrap(false) end
    if fs.SetMaxLines then fs:SetMaxLines(1) end
    self:Reface(fs, opts.fontSize or 11.5, "")
    fs:SetTextColor(1, 1, 1, 1)

    local hovered, isOpen = false, false
    local function Paint(r, g, b)
        local t = UI.ComputeAccentTiers(r, g, b)
        if hovered or isOpen then
            if btn.SetBackdropBorderColor then btn:SetBackdropBorderColor(t.lr, t.lg, t.lb, t.strokeAlpha) end
            chev:SetVertexColor(t.lr, t.lg, t.lb, t.strokeAlpha)
        else
            if btn.SetBackdropBorderColor then
                btn:SetBackdropBorderColor(PALETTE.BORDER_INPUT[1], PALETTE.BORDER_INPUT[2],
                    PALETTE.BORDER_INPUT[3], PALETTE.BORDER_INPUT[4])
            end
            chev:SetVertexColor(PALETTE.TEXT_SECONDARY[1], PALETTE.TEXT_SECONDARY[2], PALETTE.TEXT_SECONDARY[3], 1)
        end
    end
    self:TrackColor(Paint)
    Paint(self.theme())

    btn._setOpen = function(open)
        isOpen = open and true or false
        chev:SetCell(isOpen and "chevron-up" or "chevron-down")
        Paint(self.theme())
    end

    btn:SetScript("OnEnter", function()
        hovered = true
        Paint(self.theme())
    end)
    btn:SetScript("OnLeave", function()
        hovered = false
        Paint(self.theme())
    end)

    local function ResolveItems()
        if opts.itemsFn then return opts.itemsFn() or {} end
        return opts.items or {}
    end

    -- M9: return (text, isPlaceholder) so placeholder displays in TEXT_MUTED rather than bright white
    local function ComputeDisplayText()
        if opts.getText then
            local t = opts.getText()
            if t and t ~= "" then return t, false end
            if opts.placeholder and opts.placeholder ~= "" then return opts.placeholder, true end
            return "", false
        end
        if opts.get then
            local v = opts.get()
            if v ~= nil then
                for _, item in ipairs(ResolveItems()) do
                    if type(item) == "table" and not item.header and item.value == v then
                        return item.text or tostring(v), false
                    elseif type(item) ~= "table" and item == v then
                        return tostring(item), false
                    end
                end
                return tostring(v), false
            end
        end
        if opts.placeholder and opts.placeholder ~= "" then
            return opts.placeholder, true
        end
        return "", false
    end

    local function SetDisplayText(txt, isPlaceholder)
        fs:SetText(txt or "")
        if isPlaceholder then
            fs:SetTextColor(PALETTE.TEXT_MUTED[1], PALETTE.TEXT_MUTED[2], PALETTE.TEXT_MUTED[3], 1)
        else
            fs:SetTextColor(1, 1, 1, 1)
        end
        btn._isPlaceholder = isPlaceholder and true or false
    end

    btn.label = fs
    btn.chevron = chev
    btn.SetDefaultText = function(_, txt)
        local isPh = (opts.placeholder ~= nil and txt == opts.placeholder and not opts.get)
        SetDisplayText(txt, isPh)
    end
    btn.SetText = function(_, txt) SetDisplayText(txt, false) end
    btn.GetText = function() return fs:GetText() end
    btn.GetValue = function() return opts.get and opts.get() or nil end
    btn.GenerateMenu = function()
        local txt, isPh = ComputeDisplayText()
        SetDisplayText(txt, isPh)
    end
    btn.Refresh = function()
        local txt, isPh = ComputeDisplayText()
        SetDisplayText(txt, isPh)
    end

    btn:SetScript("OnClick", function()
        local items = ResolveItems()
        if #items == 0 then return end
        local curVal = opts.get and opts.get() or nil
        local menu = EnsureDropdownMenu(self)
        menu.OpenFor(btn, items, curVal, function(val, text)
            if opts.set then opts.set(val, text) end
            if opts.onSelect then opts.onSelect(val, btn, text) end
            if opts.get or opts.getText then
                local txt, isPh = ComputeDisplayText()
                SetDisplayText(txt, isPh)
            elseif opts.keepPlaceholder and opts.placeholder then
                SetDisplayText(opts.placeholder, true)
            else
                SetDisplayText(text, false)
            end
        end, math_max(btn:GetWidth() or w, opts.menuWidth or 0))
    end)

    if opts.tooltip then self:Tooltip(btn, opts.tooltip) end
    do
        local txt, isPh = ComputeDisplayText()
        SetDisplayText(txt, isPh)
    end
    return btn
end

-- ============================================================
-- Widget Factories
-- ============================================================
function PanelMixin:Section(parent, text)
    local c = CreateFrame("Frame", nil, parent)
    c:SetHeight(24)

    if self.floating then
        local tick = c:CreateTexture(nil, "ARTWORK")
        tick:SetSize(2, 11)
        tick:SetPoint("LEFT", c, "LEFT", 0, 0)

        local label = c:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        label:SetPoint("LEFT", tick, "RIGHT", 6, 0)
        self:Reface(label, 11, "")
        label:SetText(string_upper(text or ""))

        local line = c:CreateTexture(nil, "ARTWORK")
        line:SetHeight(1)
        line:SetPoint("BOTTOMLEFT", c, "BOTTOMLEFT", 0, 0)
        line:SetPoint("BOTTOMRIGHT", c, "BOTTOMRIGHT", 0, 0)
        line:SetColorTexture(1, 1, 1, 0.06)

        self:TrackColor(function(r, g, b)
            local t = UI.ComputeAccentTiers(r, g, b)
            tick:SetColorTexture(r, g, b, 1)
            label:SetTextColor(t.accentText[1], t.accentText[2], t.accentText[3], 1)
        end)
        local r, g, b = self.theme()
        local t = UI.ComputeAccentTiers(r, g, b)
        tick:SetColorTexture(r, g, b, 1)
        label:SetTextColor(t.accentText[1], t.accentText[2], t.accentText[3], 1)
        return c
    end

    local label = c:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    label:SetText(text)
    label:SetPoint("CENTER", c, "CENTER", 0, 0)
    self:Reface(label)
    self:Track(label, "fs", 1)

    local left = c:CreateTexture(nil, "ARTWORK")
    left:SetHeight(1)
    left:SetPoint("LEFT", c, "LEFT", 0, 0)
    left:SetPoint("RIGHT", label, "LEFT", -8, 0)

    local right = c:CreateTexture(nil, "ARTWORK")
    right:SetHeight(1)
    right:SetPoint("LEFT", label, "RIGHT", 8, 0)
    right:SetPoint("RIGHT", c, "RIGHT", 0, 0)

    self:TrackColor(function(r, g, b)
        left:SetColorTexture(r, g, b, 0.35)
        right:SetColorTexture(r, g, b, 0.35)
    end)
    return c
end

function PanelMixin:Checkbox(parent, opts)
    local cb = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
    cb.Text:SetText(opts.label)
    cb.Text:SetFontObject("GameFontHighlight")
    self:Reface(cb.Text)
    cb:SetChecked(opts.get())
    cb:SetScript("OnClick", function(self)
        opts.set(self:GetChecked() and true or false)
    end)
    if opts.tooltip then self:Tooltip(cb, opts.tooltip) end
    cb.Refresh = function() cb:SetChecked(opts.get()) end
    return cb
end

function PanelMixin:Button(parent, opts)
    local btn = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    btn:SetSize(opts.width or 125, opts.height or 26)
    btn:SetText(opts.text)
    self:Reface(btn:GetFontString())
    btn:SetScript("OnClick", opts.onClick)
    return btn
end

function PanelMixin:EditBox(parent, opts)
    local box = CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
    box:SetSize(opts.width or 120, opts.height or 20)
    box:SetAutoFocus(false)
    box:SetFontObject("GameFontHighlight")
    self:Reface(box)
    if opts.maxLetters then box:SetMaxLetters(opts.maxLetters) end
    if opts.numeric then box:SetNumeric(true) end
    if opts.justify then box:SetJustifyH(opts.justify) end
    box:SetText(opts.get() or "")
    box:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    box:SetScript("OnEscapePressed", function(self) self:SetText(opts.get() or ""); self:ClearFocus() end)
    box:SetScript("OnEditFocusLost", function(self) opts.set(self:GetText()) end)
    self:Track(box, "fs", 1)
    box.Refresh = function() box:SetText(opts.get() or "") end
    return box
end

function PanelMixin:Slider(parent, opts)
    local frame = CreateFrame("Frame", nil, parent)

    local slider = CreateFrame("Slider", nil, frame, "OptionsSliderTemplate")
    slider:SetWidth((opts.width or 260) - 56)
    if opts.inline then
        frame:SetSize(opts.width or 260, 24)
        slider:SetPoint("LEFT", frame, "LEFT", 0, 0)
    else
        frame:SetSize(opts.width or 260, 44)
        local label = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        label:SetPoint("TOPLEFT", 0, 0)
        label:SetText(opts.label)
        self:Reface(label)
        slider:SetPoint("TOPLEFT", label, "BOTTOMLEFT", 0, -4)
    end
    slider:SetMinMaxValues(opts.min, opts.max)
    slider:SetValueStep(opts.step or 1)
    slider:SetObeyStepOnDrag(true)
    if slider.Low  then slider.Low:SetText("")  end
    if slider.High then slider.High:SetText("") end
    if slider.Text then slider.Text:SetText("") end

    local box = CreateFrame("EditBox", nil, frame, "InputBoxTemplate")
    box:SetSize(50, 20)
    box:SetPoint("LEFT", slider, "RIGHT", 8, 0)
    box:SetAutoFocus(false)
    box:SetNumeric(not opts.allowFloat)
    box:SetJustifyH("CENTER")
    box:SetFontObject("GameFontHighlight")
    self:Reface(box)
    if not opts.boxColor then self:Track(box, "fs", 1) end

    local function setText(v)
        box:SetText(opts.format and opts.format(v) or tostring(math_floor(v + 0.5)))
    end

    slider:SetValue(opts.get())
    setText(opts.get())

    slider:SetScript("OnValueChanged", function(self, v)
        if opts.step and opts.step >= 1 then v = math_floor(v + 0.5) end
        setText(v)
        opts.set(v)
    end)
    box:SetScript("OnEnterPressed", function(self)
        local v = tonumber(self:GetText())
        if v then
            v = math_max(opts.min, math_min(opts.max, v))
            slider:SetValue(v)
        end
        self:ClearFocus()
    end)
    box:SetScript("OnEscapePressed", function(self) setText(slider:GetValue()); self:ClearFocus() end)

    frame.slider = slider
    frame.Refresh = function()
        slider:SetValue(opts.get())
        setText(opts.get())
    end
    local function Heal()
        box:SetFontObject("GameFontHighlight")
        self:Reface(box)
        if opts.boxColor then box:SetTextColor(opts.boxColor[1], opts.boxColor[2], opts.boxColor[3])
        elseif self.theme then box:SetTextColor(self.theme()) end
        -- Clearing forces the first text repaint.
        box:SetText("")
        setText(opts.get())
    end
    box:HookScript("OnShow", function()
        setText(opts.get())
        C_Timer.After(0, Heal)
    end)
    -- OnUpdate heals boxes whose creation-time OnShow ran before the hook existed.
    box:SetScript("OnUpdate", function(self)
        self:SetScript("OnUpdate", nil)
        Heal()
    end)
    return frame
end

function PanelMixin:SliderWithBar(parent, opts)
    local frame = self:Slider(parent, opts)

    local barBG = CreateFrame("Frame", nil, frame, BackdropTemplateMixin and "BackdropTemplate" or nil)
    barBG:SetPoint("TOPLEFT", frame.slider, "BOTTOMLEFT", 0, -2)
    barBG:SetSize(frame.slider:GetWidth(), 6)
    if barBG.SetBackdrop then
        barBG:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8" })
        barBG:SetBackdropColor(0, 0, 0, 0.5)
    end

    local fill = barBG:CreateTexture(nil, "ARTWORK")
    fill:SetPoint("TOPLEFT", barBG, "TOPLEFT", 0, 0)
    fill:SetPoint("BOTTOMLEFT", barBG, "BOTTOMLEFT", 0, 0)
    self:TrackColor(function(r, g, b) fill:SetColorTexture(r, g, b, 0.8) end)

    local function updateFill(v)
        local pct = (v - opts.min) / (opts.max - opts.min)
        fill:SetWidth(math_max(1, barBG:GetWidth() * math_max(0, math_min(1, pct))))
    end

    frame.slider:HookScript("OnValueChanged", function(_, v) updateFill(v) end)
    C_Timer.After(0, function() updateFill(opts.get()) end)
    return frame
end

function PanelMixin:Dropdown(parent, opts)
    if self.floating then
        local frame = CreateFrame("Frame", nil, parent)
        local dd = self:FlatDropdown(frame, {
            name    = opts.name,
            width   = opts.width or 220,
            height  = opts.height or 24,
            items   = opts.items,
            itemsFn = opts.itemsFn,
            get     = opts.get,
            set     = opts.set,
            tooltip = opts.tooltip,
        })
        if opts.label and opts.label ~= "" then
            local label = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
            label:SetText(opts.label)
            label:SetTextColor(1, 1, 1, 1)
            self:Reface(label, 12, "")
            if opts.inline then
                frame:SetSize((opts.width or 220) + (label:GetStringWidth() or 60) + 12, 28)
                label:SetPoint("LEFT", 0, 0)
                dd:SetPoint("LEFT", label, "RIGHT", 12, 0)
            else
                frame:SetSize(opts.width or 220, 44)
                label:SetPoint("TOPLEFT", 0, 0)
                dd:SetPoint("TOPLEFT", label, "BOTTOMLEFT", 0, -4)
            end
        else
            frame:SetSize(opts.width or 220, opts.height or 24)
            dd:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, 0)
        end
        frame.dropdown = dd
        frame.Refresh = function() dd:Refresh() end
        return frame
    end

    local frame = CreateFrame("Frame", nil, parent)

    local label = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    label:SetText(opts.label or "")
    self:Reface(label)

    local dd = CreateFrame("DropdownButton", nil, frame, "WowStyle1DropdownTemplate")
    dd:SetWidth(opts.width or 220)

    if opts.inline then
        frame:SetSize((opts.width or 220) + label:GetStringWidth() + 12, 32)
        label:SetPoint("LEFT", 0, 0)
        dd:SetPoint("LEFT", label, "RIGHT", 12, 0)
    else
        frame:SetSize(opts.width or 220, 44)
        label:SetPoint("TOPLEFT", 0, 0)
        dd:SetPoint("TOPLEFT", label, "BOTTOMLEFT", 0, -4)
    end

    local function CurrentText()
        local v = opts.get()
        for _, item in ipairs(opts.items) do
            if item.value == v then return item.text end
        end
        return ""
    end

    dd:SetupMenu(function(_, root)
        for _, item in ipairs(opts.items) do
            root:CreateRadio(item.text,
                function() return opts.get() == item.value end,
                function() opts.set(item.value); dd:SetDefaultText(CurrentText()); dd:GenerateMenu() end)
        end
    end)
    dd:SetDefaultText(CurrentText())

    frame.dropdown = dd
    frame.Refresh = function() dd:SetDefaultText(CurrentText()); dd:GenerateMenu() end
    return frame
end

function PanelMixin:ColorSwatch(parent, opts)
    local sz = opts.size or 14
    local btn = CreateFrame("Button", nil, parent)
    btn:SetSize(sz, sz)

    local border = btn:CreateTexture(nil, "BORDER")
    border:SetAllPoints(true)
    border:SetColorTexture(1, 1, 1, 0.22)

    local tex = btn:CreateTexture(nil, "ARTWORK")
    tex:SetPoint("TOPLEFT", 1, -1)
    tex:SetPoint("BOTTOMRIGHT", -1, 1)
    local c = opts.get()
    tex:SetColorTexture(c.r, c.g, c.b, 1)

    btn:SetScript("OnClick", function()
        local cur = opts.get()
        local function apply()
            local nr, ng, nb = ColorPickerFrame:GetColorRGB()
            tex:SetColorTexture(nr, ng, nb, 1)
            opts.set(nr, ng, nb)
        end
        ColorPickerFrame:SetupColorPickerAndShow({
            r = cur.r, g = cur.g, b = cur.b,
            swatchFunc = apply,
            cancelFunc = function(prev)
                if prev then
                    tex:SetColorTexture(prev.r, prev.g, prev.b, 1)
                    opts.set(prev.r, prev.g, prev.b)
                end
            end,
        })
    end)

    btn.Refresh = function()
        local cc = opts.get()
        tex:SetColorTexture(cc.r, cc.g, cc.b, 1)
    end
    return btn
end

function PanelMixin:Carousel(parent, opts)
    local frame = CreateFrame("Frame", nil, parent)
    frame:SetSize(opts.width or 200, 24)

    local left = CreateFrame("Button", nil, frame)
    left:SetSize(24, 24)
    left:SetPoint("LEFT", 0, 0)
    left:SetNormalAtlas("common-icon-backarrow")
    left:SetHighlightAtlas("common-icon-backarrow")

    local right = CreateFrame("Button", nil, frame)
    right:SetSize(24, 24)
    right:SetPoint("RIGHT", 0, 0)
    right:SetNormalAtlas("common-icon-forwardarrow")
    right:SetHighlightAtlas("common-icon-forwardarrow")

    local center = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    center:SetPoint("LEFT", left, "RIGHT", 4, 0)
    center:SetPoint("RIGHT", right, "LEFT", -4, 0)
    center:SetJustifyH("CENTER")
    self:Reface(center)

    local function indexOf(v)
        for i, item in ipairs(opts.items) do
            if item.value == v then return i end
        end
        return 1
    end
    local function refresh()
        local i = indexOf(opts.get())
        center:SetText(opts.items[i].text)
    end
    local function step(dir)
        local i = indexOf(opts.get()) + dir
        if i < 1 then i = #opts.items elseif i > #opts.items then i = 1 end
        opts.set(opts.items[i].value)
        refresh()
    end

    left:SetScript("OnClick", function() step(-1) end)
    right:SetScript("OnClick", function() step(1) end)
    refresh()

    frame.Refresh = refresh
    return frame
end

function PanelMixin:Note(parent, text)
    local fs = parent:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    fs:SetTextColor(PALETTE.TEXT_SECONDARY[1], PALETTE.TEXT_SECONDARY[2], PALETTE.TEXT_SECONDARY[3])
    fs:SetJustifyH("LEFT")
    fs:SetText(text)
    self:Reface(fs)
    return fs
end

function PanelMixin:Tooltip(widget, text)
    widget:HookScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(text, 1, 1, 1, 1, true)
        GameTooltip:Show()
    end)
    widget:HookScript("OnLeave", function() GameTooltip:Hide() end)
end

-- ============================================================
-- Flat Dark-Slate Widget Factories (NemFramework v3.5 Machined Lit Slate)
-- ============================================================
function PanelMixin:FlatButton(parent, opts)
    opts = opts or {}
    local variant = opts.variant
    if not variant and (opts.primary or opts.isPrimary) then
        variant = "primary"
    end
    variant = variant or "default"
    local bw = opts.width or 110
    local bh = opts.height or 26

    local btn = CreateFrame("Button", nil, parent,
        BackdropTemplateMixin and "BackdropTemplate" or nil)
    btn:SetSize(bw, bh)
    ApplyFlatBackdrop(btn, { 0, 0, 0, 0 }, 0, 0, 0, 0)
    local plateFill, plateTex = UI.ApplyMachinedPlate(btn, PALETTE.BG_RAISED)

    -- Reusable additive light pipe + E3 top-down class ADD wash (0.10 -> 0) & 1px top white specular (0.07)
    local pipe = UI.ApplyLightPipe(btn, {
        coreHeight = 2,
        glowHeight = math_max(12, math_floor(bh * 0.62)),
    })

    local primaryWash = btn:CreateTexture(nil, "ARTWORK", nil, 0)
    primaryWash:SetPoint("TOPLEFT", btn, "TOPLEFT", 1, -1)
    primaryWash:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", -1, 1)
    SetAdditiveSafe(primaryWash)
    primaryWash:Hide()
    btn.primaryWash = primaryWash

    local primarySpecular = btn:CreateTexture(nil, "ARTWORK", nil, 2)
    primarySpecular:SetHeight(1)
    primarySpecular:SetPoint("TOPLEFT", btn, "TOPLEFT", 1, -1)
    primarySpecular:SetPoint("TOPRIGHT", btn, "TOPRIGHT", -1, -1)
    primarySpecular:SetColorTexture(1, 1, 1, 0.07)
    SetAdditiveSafe(primarySpecular)
    primarySpecular:Hide()
    btn.primarySpecular = primarySpecular

    local hl = btn:CreateTexture(nil, "HIGHLIGHT")
    hl:SetPoint("TOPLEFT", btn, "TOPLEFT", 1, -1)
    hl:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", -1, 1)
    btn.hl = hl

    local fs = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    fs:SetPoint("CENTER", btn, "CENTER", 0, 0)
    self:Reface(fs, opts.fontSize or 11, "")
    if btn.SetFontString then btn:SetFontString(fs) end
    btn.label = fs
    btn:SetText(opts.text or "")

    local iconTex
    if opts.icon then
        iconTex = self:KitIcon(btn, opts.icon, opts.iconSize or 11, "OVERLAY")
        iconTex:SetPoint("CENTER", btn, "CENTER", 0, 0)
        btn.icon = iconTex
    end

    local hovered = false
    local function Paint(r, g, b)
        local t = UI.ComputeAccentTiers(r, g, b)
        if btn.IsEnabled and not btn:IsEnabled() then
            plateFill:SetColorTexture(0.06, 0.08, 0.12, 0.85)
            plateFill:Show()
            plateTex:Show()
            primaryWash:Hide()
            primarySpecular:Hide()
            if btn.SetBackdropBorderColor then btn:SetBackdropBorderColor(1, 1, 1, 0.05) end
            if variant == "primary" then
                pipe:Paint(r, g, b, "disabled")
            else
                pipe:Paint(r, g, b, "hidden")
            end
            fs:SetTextColor(PALETTE.TEXT_MUTED[1], PALETTE.TEXT_MUTED[2], PALETTE.TEXT_MUTED[3], 1)
            if iconTex then iconTex:SetVertexColor(PALETTE.TEXT_MUTED[1], PALETTE.TEXT_MUTED[2], PALETTE.TEXT_MUTED[3], 0.75) end
            return
        end
        if variant == "primary" then
            local bg = hovered and PALETTE.BG_CTA_HOV or PALETTE.BG_CTA
            plateFill:SetColorTexture(bg[1], bg[2], bg[3], bg[4])
            plateFill:Show()
            plateTex:Show()
            SetGradientSafe(primaryWash, "VERTICAL", t.r, t.g, t.b, 0, t.r, t.g, t.b, 0.10)
            SetAdditiveSafe(primaryWash)
            primaryWash:Show()
            primarySpecular:Show()
            if btn.SetBackdropBorderColor then
                if hovered then
                    btn:SetBackdropBorderColor(t.lr, t.lg, t.lb, Clamp(0.32 * t.k, 0.22, 0.48))
                else
                    btn:SetBackdropBorderColor(1, 1, 1, 0.12)
                end
            end
            pipe:Paint(r, g, b, hovered and "hover" or "idle")
            hl:SetColorTexture(1, 1, 1, 0.05)
            fs:SetTextColor(1, 1, 1, 1)
            if iconTex then iconTex:SetVertexColor(1, 1, 1, 1) end
        elseif variant == "danger" then
            -- Quiet tertiary style: R4-3 full secondary-button text contrast (0.84, 0.89, 0.97) idle; red on hover
            pipe:Paint(r, g, b, "hidden")
            primaryWash:Hide()
            primarySpecular:Hide()
            if hovered then
                plateFill:SetColorTexture(0.78, 0.18, 0.18, 0.28)
                plateFill:Show()
                plateTex:Hide()
                if btn.SetBackdropBorderColor then btn:SetBackdropBorderColor(0.94, 0.27, 0.27, 0.65) end
                fs:SetTextColor(1.0, 0.86, 0.86, 1)
                if iconTex then iconTex:SetVertexColor(1.0, 0.86, 0.86, 1) end
            else
                plateFill:Hide()
                plateTex:Hide()
                if btn.SetBackdropBorderColor then btn:SetBackdropBorderColor(1, 1, 1, 0.12) end
                fs:SetTextColor(0.84, 0.89, 0.97, 1)
                if iconTex then iconTex:SetVertexColor(0.84, 0.89, 0.97, 1) end
            end
            hl:SetColorTexture(0, 0, 0, 0)
        else
            pipe:Paint(r, g, b, "hidden")
            primaryWash:Hide()
            primarySpecular:Hide()
            plateFill:Show()
            plateTex:Show()
            if hovered then
                plateFill:SetColorTexture(PALETTE.BG_RAISED_HOV[1], PALETTE.BG_RAISED_HOV[2],
                    PALETTE.BG_RAISED_HOV[3], PALETTE.BG_RAISED_HOV[4])
                if btn.SetBackdropBorderColor then btn:SetBackdropBorderColor(1, 1, 1, 0.18) end
                if iconTex then iconTex:SetVertexColor(1, 1, 1, 1) end
            else
                plateFill:SetColorTexture(PALETTE.BG_RAISED[1], PALETTE.BG_RAISED[2],
                    PALETTE.BG_RAISED[3], PALETTE.BG_RAISED[4])
                if btn.SetBackdropBorderColor then btn:SetBackdropBorderColor(0, 0, 0, 0) end
                if iconTex then iconTex:SetVertexColor(0.84, 0.88, 0.94, 1) end
            end
            hl:SetColorTexture(1, 1, 1, 0.04)
            fs:SetTextColor(1, 1, 1, 1)
        end
    end

    self:TrackColor(Paint)
    Paint(self.theme())

    btn:SetScript("OnEnter", function()
        hovered = true
        Paint(self.theme())
    end)
    btn:SetScript("OnLeave", function()
        hovered = false
        Paint(self.theme())
    end)
    btn:SetScript("OnEnable", function() Paint(self.theme()) end)
    btn:SetScript("OnDisable", function() Paint(self.theme()) end)
    if opts.onClick then btn:SetScript("OnClick", opts.onClick) end
    if opts.tooltip then self:Tooltip(btn, opts.tooltip) end
    btn.SetVariant = function(_, v)
        variant = v or "default"
        Paint(self.theme())
    end
    return btn
end

function PanelMixin:ToggleSwitch(parent, opts)
    opts = opts or {}
    local w = opts.width or 32
    local h = opts.height or 17
    local knobSz = math_max(9, h - 6)

    local cb = CreateFrame("CheckButton", nil, parent,
        BackdropTemplateMixin and "BackdropTemplate" or nil)
    cb:SetSize(w, h)
    ApplyFlatBackdrop(cb, { 0, 0, 0, 0 }, PALETTE.BORDER_INPUT[1],
        PALETTE.BORDER_INPUT[2], PALETTE.BORDER_INPUT[3], PALETTE.BORDER_INPUT[4])
    UI.ApplyRecessedWell(cb)

    -- M2: neutral recessed well track; ON uses internal ADD nem-glow + 1px bottom class rim + haloed bright thumb
    local trackGlow = cb:CreateTexture(nil, "ARTWORK", nil, 0)
    trackGlow:SetPoint("TOPLEFT", cb, "TOPLEFT", 1, -1)
    trackGlow:SetPoint("BOTTOMRIGHT", cb, "BOTTOMRIGHT", -1, 1)
    if trackGlow.SetTexture then trackGlow:SetTexture(GLOW_TEXTURE) end
    SetAdditiveSafe(trackGlow)
    DisablePixelSnap(trackGlow)
    trackGlow:Hide()
    cb.trackGlow = trackGlow

    local bottomRim = cb:CreateTexture(nil, "ARTWORK", nil, 1)
    bottomRim:SetHeight(1)
    bottomRim:SetPoint("BOTTOMLEFT", cb, "BOTTOMLEFT", 1, 1)
    bottomRim:SetPoint("BOTTOMRIGHT", cb, "BOTTOMRIGHT", -1, 1)
    bottomRim:Hide()
    cb.bottomRim = bottomRim

    local knobHalo = cb:CreateTexture(nil, "ARTWORK", nil, 2)
    knobHalo:SetSize(knobSz + 8, knobSz + 6)
    if knobHalo.SetTexture then knobHalo:SetTexture(GLOW_TEXTURE) end
    SetAdditiveSafe(knobHalo)
    DisablePixelSnap(knobHalo)
    knobHalo:Hide()

    local knobRim = cb:CreateTexture(nil, "ARTWORK", nil, 3)
    knobRim:SetSize(knobSz, knobSz)

    local knob = cb:CreateTexture(nil, "OVERLAY", nil, 1)
    knob:SetSize(math_max(5, knobSz - 2), math_max(5, knobSz - 2))
    cb.knob = knob

    local function Paint(r, g, b)
        local t = UI.ComputeAccentTiers(r, g, b)
        local on = cb:GetChecked() and true or false
        knobRim:ClearAllPoints()
        knob:ClearAllPoints()
        knobHalo:ClearAllPoints()
        if on then
            if cb.SetBackdropBorderColor then
                cb:SetBackdropBorderColor(1, 1, 1, 0.14)
            end
            if trackGlow.SetVertexColor then
                trackGlow:SetVertexColor(t.lr, t.lg, t.lb, t.toggleGlowA)
            end
            trackGlow:Show()
            bottomRim:SetColorTexture(t.lr, t.lg, t.lb, 0.90)
            bottomRim:Show()
            knobRim:SetPoint("RIGHT", cb, "RIGHT", -2, 0)
            knobRim:SetColorTexture(t.lr, t.lg, t.lb, 1.0)
            knob:SetPoint("CENTER", knobRim, "CENTER", 0, 0)
            knob:SetColorTexture(0.95, 0.97, 1.0, 1.0)
            knobHalo:SetPoint("CENTER", knobRim, "CENTER", 0, -1)
            if knobHalo.SetVertexColor then
                knobHalo:SetVertexColor(t.lr, t.lg, t.lb, Clamp(0.36 * t.k, 0.22, 0.50))
            end
            knobHalo:Show()
        else
            trackGlow:Hide()
            bottomRim:Hide()
            knobHalo:Hide()
            if cb.SetBackdropBorderColor then
                cb:SetBackdropBorderColor(PALETTE.BORDER_INPUT[1], PALETTE.BORDER_INPUT[2],
                    PALETTE.BORDER_INPUT[3], PALETTE.BORDER_INPUT[4])
            end
            knobRim:SetPoint("LEFT", cb, "LEFT", 2, 0)
            knobRim:SetColorTexture(0.46, 0.52, 0.62, 0.92)
            knob:SetPoint("CENTER", knobRim, "CENTER", 0, 0)
            knob:SetColorTexture(0.36, 0.41, 0.50, 0.95)
        end
    end

    self:TrackColor(Paint)
    local initial = opts.get and (opts.get() and true or false) or false
    cb:SetChecked(initial)
    Paint(self.theme())

    cb:SetScript("OnClick", function(s)
        local on = s:GetChecked() and true or false
        Paint(self.theme())
        if opts.set then opts.set(on) end
    end)
    if opts.tooltip then self:Tooltip(cb, opts.tooltip) end
    cb.Refresh = function()
        if opts.get then cb:SetChecked(opts.get() and true or false) end
        Paint(self.theme())
    end
    return cb
end

function PanelMixin:SegmentedControl(parent, opts)
    opts = opts or {}
    local items = opts.items or {}
    local count = #items
    local h = opts.height or 24
    local totalW = opts.width or math_max(264, count * 88)

    local frame = CreateFrame("Frame", nil, parent,
        BackdropTemplateMixin and "BackdropTemplate" or nil)
    frame:SetSize(totalW, h)
    ApplyFlatBackdrop(frame, { 0, 0, 0, 0 }, PALETTE.BORDER_INPUT[1],
        PALETTE.BORDER_INPUT[2], PALETTE.BORDER_INPUT[3], PALETTE.BORDER_INPUT[4])
    UI.ApplyRecessedWell(frame)

    local segBtns = {}
    local innerW = math_max(count, totalW - 2)

    local function Paint(r, g, b)
        local t = UI.ComputeAccentTiers(r, g, b)
        local cur = opts.get and opts.get() or nil
        for _, entry in ipairs(segBtns) do
            local active = (entry.value == cur)
            if active then
                -- M2: neutral raised machined slate + 2px solid bottom core + ADD glow (zero khaki!)
                entry.bg:SetColorTexture(PALETTE.BG_RAISED[1], PALETTE.BG_RAISED[2], PALETTE.BG_RAISED[3], 1.00)
                entry.glow:Show()
                if entry.glow.SetVertexColor then
                    entry.glow:SetVertexColor(t.lr, t.lg, t.lb, Clamp(0.20 * t.k, 0.12, 0.30))
                end
                entry.indicator:SetColorTexture(t.lr, t.lg, t.lb, 1)
                entry.indicator:Show()
                entry.label:SetTextColor(1, 1, 1, 1)
            else
                entry.bg:SetColorTexture(0, 0, 0, 0)
                entry.glow:Hide()
                entry.indicator:Hide()
                entry.label:SetTextColor(PALETTE.TEXT_SECONDARY[1], PALETTE.TEXT_SECONDARY[2], PALETTE.TEXT_SECONDARY[3], 1)
            end
        end
    end

    for i, item in ipairs(items) do
        local btn = CreateFrame("Button", nil, frame)

        local bg = btn:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints(true)
        local glow = btn:CreateTexture(nil, "ARTWORK", nil, 0)
        glow:SetHeight(math_max(10, math_floor((h - 2) * 0.60)))
        glow:SetPoint("BOTTOMLEFT", btn, "BOTTOMLEFT", 0, 0)
        glow:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", 0, 0)
        if glow.SetTexture then glow:SetTexture(GLOW_TEXTURE) end
        SetAdditiveSafe(glow)
        DisablePixelSnap(glow)
        glow:Hide()

        local hl = btn:CreateTexture(nil, "HIGHLIGHT")
        hl:SetAllPoints(true)
        hl:SetColorTexture(1, 1, 1, 0.05)

        local indicator = btn:CreateTexture(nil, "ARTWORK", nil, 2)
        indicator:SetHeight(2)
        indicator:SetPoint("BOTTOMLEFT", btn, "BOTTOMLEFT", 0, 0)
        indicator:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", 0, 0)
        indicator:Hide()

        local fs = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        fs:SetPoint("CENTER", 0, 1)
        self:Reface(fs, 11, "")
        fs:SetText(item.text or "")

        if i > 1 then
            local sep = btn:CreateTexture(nil, "ARTWORK", nil, 1)
            sep:SetWidth(1)
            sep:SetPoint("TOPLEFT", btn, "TOPLEFT", 0, 0)
            sep:SetPoint("BOTTOMLEFT", btn, "BOTTOMLEFT", 0, 0)
            sep:SetColorTexture(1, 1, 1, 0.08)
        end

        local val = item.value
        btn:SetScript("OnClick", function()
            if opts.set then opts.set(val) end
            Paint(self.theme())
        end)

        segBtns[i] = { button = btn, bg = bg, glow = glow, indicator = indicator, label = fs, value = val, text = item.text or "" }
    end

    -- R3-7: Content-weighted segment widths (unless opts.equalWidths is explicitly true)
    -- Guarantees >= 10px side padding on longer labels like "Thick Outline" and "Intense Pulse"
    if count > 0 then
        local segWidths = {}
        if opts.equalWidths then
            local baseW = math_floor(innerW / count)
            for i = 1, count do
                segWidths[i] = (i == count) and (innerW - baseW * (count - 1)) or baseW
            end
        else
            local weights = {}
            local totalWeight = 0
            for i = 1, count do
                local fs = segBtns[i].label
                local tw = (fs.GetUnboundedStringWidth and fs:GetUnboundedStringWidth())
                    or (fs.GetStringWidth and fs:GetStringWidth()) or 0
                if not tw or tw <= 0 then tw = #segBtns[i].text * 6.5 end
                local w = tw + 24
                weights[i] = w
                totalWeight = totalWeight + w
            end
            local used = 0
            for i = 1, count do
                if i == count then
                    segWidths[i] = math_max(20, innerW - used)
                else
                    local bw = math_max(20, math_floor(innerW * (weights[i] / totalWeight) + 0.5))
                    segWidths[i] = bw
                    used = used + bw
                end
            end
        end

        local x = 1
        for i = 1, count do
            local btn = segBtns[i].button
            local bw = segWidths[i]
            btn:SetSize(bw, h - 2)
            btn:SetPoint("LEFT", frame, "LEFT", x, 0)
            x = x + bw
        end
    end

    self:TrackColor(Paint)
    Paint(self.theme())
    frame.buttons = segBtns
    frame.Refresh = function() Paint(self.theme()) end
    return frame
end

function PanelMixin:FlatEditBox(parent, opts)
    opts = opts or {}
    local box = CreateFrame("EditBox", nil, parent,
        BackdropTemplateMixin and "BackdropTemplate" or nil)
    box:SetSize(opts.width or 140, opts.height or 22)
    box:SetAutoFocus(false)
    box:SetFontObject("GameFontHighlight")
    self:Reface(box, opts.fontSize or 11.5, "")
    local leftInset = opts.leftInset or (opts.searchIcon and 22 or 6)
    local rightInset = opts.rightInset or (opts.clearButton and 20 or 6)
    if box.SetTextInsets then box:SetTextInsets(leftInset, rightInset, 0, 0) end
    if opts.maxLetters then box:SetMaxLetters(opts.maxLetters) end
    if opts.numeric then box:SetNumeric(true) end
    if opts.justify then box:SetJustifyH(opts.justify) end

    ApplyFlatBackdrop(box, { 0, 0, 0, 0 }, PALETTE.BORDER_INPUT[1],
        PALETTE.BORDER_INPUT[2], PALETTE.BORDER_INPUT[3], PALETTE.BORDER_INPUT[4])
    UI.ApplyRecessedWell(box)

    local searchGlyph
    if opts.searchIcon then
        searchGlyph = self:KitIcon(box, "search", 12, "OVERLAY")
        searchGlyph:SetPoint("LEFT", box, "LEFT", 6, 0)
        searchGlyph:SetVertexColor(PALETTE.TEXT_MUTED[1], PALETTE.TEXT_MUTED[2], PALETTE.TEXT_MUTED[3], 1)
        box.searchIcon = searchGlyph
    end

    local clearBtn
    if opts.clearButton then
        clearBtn = CreateFrame("Button", nil, box)
        clearBtn:SetSize(16, 16)
        clearBtn:SetPoint("RIGHT", box, "RIGHT", -3, 0)
        local cIcon = self:KitIcon(clearBtn, "close-x", 9, "OVERLAY")
        cIcon:SetPoint("CENTER", clearBtn, "CENTER", 0, 0)
        cIcon:SetVertexColor(PALETTE.TEXT_MUTED[1], PALETTE.TEXT_MUTED[2], PALETTE.TEXT_MUTED[3], 1)
        clearBtn:SetScript("OnEnter", function() cIcon:SetVertexColor(1, 1, 1, 1) end)
        clearBtn:SetScript("OnLeave", function()
            cIcon:SetVertexColor(PALETTE.TEXT_MUTED[1], PALETTE.TEXT_MUTED[2], PALETTE.TEXT_MUTED[3], 1)
        end)
        clearBtn:SetScript("OnClick", function()
            box:SetText("")
            box:ClearFocus()
            if opts.onTextChanged then opts.onTextChanged(box, "", true) end
        end)
        clearBtn:Hide()
        box.clearButton = clearBtn
    end

    local focused, hovered, locked = false, false, false
    local customColor = opts.textColor
    local function Paint(r, g, b)
        local t = UI.ComputeAccentTiers(r, g, b)
        if box.SetBackdropBorderColor then
            if locked then
                box:SetBackdropBorderColor(1, 1, 1, 0.08)
            elseif focused or hovered then
                box:SetBackdropBorderColor(t.lr, t.lg, t.lb, t.strokeAlpha)
            else
                box:SetBackdropBorderColor(PALETTE.BORDER_INPUT[1], PALETTE.BORDER_INPUT[2],
                    PALETTE.BORDER_INPUT[3], PALETTE.BORDER_INPUT[4])
            end
        end
        if searchGlyph then
            if focused then
                searchGlyph:SetVertexColor(t.lr, t.lg, t.lb, t.strokeAlpha)
            else
                searchGlyph:SetVertexColor(PALETTE.TEXT_MUTED[1], PALETTE.TEXT_MUTED[2], PALETTE.TEXT_MUTED[3], 1)
            end
        end
        if locked then
            box:SetTextColor(PALETTE.TEXT_LOCKED[1], PALETTE.TEXT_LOCKED[2], PALETTE.TEXT_LOCKED[3], 1)
        elseif customColor then
            box:SetTextColor(customColor[1] or customColor.r or 1,
                customColor[2] or customColor.g or 1,
                customColor[3] or customColor.b or 1, 1)
        elseif opts.accentText then
            box:SetTextColor(t.accentText[1], t.accentText[2], t.accentText[3], 1)
        else
            box:SetTextColor(1, 1, 1, 1)
        end
    end
    self:TrackColor(Paint)
    Paint(self.theme())

    local phFS
    if opts.placeholder then
        phFS = box:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        phFS:SetPoint("LEFT", box, "LEFT", leftInset, 0)
        phFS:SetPoint("RIGHT", box, "RIGHT", -rightInset, 0)
        phFS:SetJustifyH(opts.justify or "LEFT")
        phFS:SetText(opts.placeholder)
        phFS:SetTextColor(PALETTE.TEXT_MUTED[1], PALETTE.TEXT_MUTED[2], PALETTE.TEXT_MUTED[3], 0.90)
        self:Reface(phFS, opts.fontSize or 11, "")
        box.placeholderFS = phFS
    end

    local function SyncPlaceholder()
        local txt = box:GetText()
        local empty = (not txt or txt == "")
        if phFS then phFS:SetShown(empty) end
        if clearBtn then clearBtn:SetShown(not empty) end
    end

    if opts.get then box:SetText(opts.get() or "") end
    SyncPlaceholder()

    box:SetScript("OnEnter", function()
        hovered = true
        Paint(self.theme())
    end)
    box:SetScript("OnLeave", function()
        hovered = false
        Paint(self.theme())
    end)
    box:SetScript("OnEditFocusGained", function()
        focused = true
        Paint(self.theme())
    end)
    box:SetScript("OnEditFocusLost", function(s)
        focused = false
        Paint(self.theme())
        SyncPlaceholder()
        if opts.set then opts.set(s:GetText()) end
    end)
    box:SetScript("OnEnterPressed", function(s) s:ClearFocus() end)
    box:SetScript("OnEscapePressed", function(s)
        if opts.get then s:SetText(opts.get() or "") end
        SyncPlaceholder()
        s:ClearFocus()
    end)
    box:SetScript("OnTextChanged", function(s, isUser)
        SyncPlaceholder()
        if opts.onTextChanged then opts.onTextChanged(s, s:GetText(), isUser) end
    end)

    box.SetTextColorOverride = function(_, cr, cg, cb)
        if cr == nil then
            customColor = nil
        elseif type(cr) == "table" then
            customColor = cr
        else
            customColor = { cr, cg, cb }
        end
        Paint(self.theme())
    end
    -- R3-8: Legible locked-input state (TEXT_LOCKED 0.58, 0.64, 0.74 at full 1.0 alpha -> >= 4.8:1 contrast on #05080f)
    box.SetLocked = function(_, isLocked)
        locked = isLocked and true or false
        if box.SetEnabled then box:SetEnabled(not locked) end
        box:EnableMouse(not locked)
        if locked then
            focused = false
            hovered = false
            box:ClearFocus()
        end
        box:SetAlpha(1)
        Paint(self.theme())
    end
    box.IsLocked = function() return locked end
    box.Refresh = function()
        if opts.get then box:SetText(opts.get() or "") end
        SyncPlaceholder()
        Paint(self.theme())
    end
    return box
end

-- M8: Convenience search input with leading 12x12 search glyph + clear button
function PanelMixin:CreateSearchBox(parent, opts)
    opts = opts or {}
    local copy = {}
    for k, v in pairs(opts) do copy[k] = v end
    copy.searchIcon = true
    if copy.clearButton == nil then copy.clearButton = true end
    copy.height = copy.height or 24
    copy.whiteText = true
    return self:FlatEditBox(parent, copy)
end

-- M4: Circular radio control using supersampled nem-kit (2,2) radio-dot ring + glowing inner class dot
-- Zero square checkbox border; shared by /nemsetup and any mutually exclusive choice list.
function PanelMixin:RadioButton(parent, opts)
    opts = opts or {}
    local sz = opts.size or 16
    local selected = (opts.get and (opts.get() and true or false)) or (opts.selected and true or false) or false
    local hovered = false

    local btn = CreateFrame("Button", nil, parent)
    btn:SetHeight(opts.height or (opts.sublabel and 34 or 22))
    if opts.width then btn:SetWidth(opts.width) end

    local ringFrame = CreateFrame("Frame", nil, btn)
    ringFrame:SetSize(sz, sz)
    ringFrame:SetPoint("LEFT", btn, "LEFT", 0, opts.sublabel and 5 or 0)

    local halo = ringFrame:CreateTexture(nil, "BACKGROUND", nil, 0)
    halo:SetSize(sz + 8, sz + 8)
    halo:SetPoint("CENTER", ringFrame, "CENTER", 0, 0)
    if halo.SetTexture then halo:SetTexture(GLOW_TEXTURE) end
    SetAdditiveSafe(halo)
    DisablePixelSnap(halo)
    halo:Hide()

    local outerRing = self:KitIcon(ringFrame, "radio-dot", sz, "ARTWORK")
    outerRing:SetPoint("CENTER", ringFrame, "CENTER", 0, 0)

    local cavity = self:KitIcon(ringFrame, "radio-dot", math_max(8, sz - 3), "ARTWORK")
    if cavity.SetDrawLayer then cavity:SetDrawLayer("ARTWORK", 1) end
    cavity:SetPoint("CENTER", ringFrame, "CENTER", 0, 0)
    cavity:SetVertexColor(PALETTE.BG_WELL[1], PALETTE.BG_WELL[2], PALETTE.BG_WELL[3], 1)

    local innerDot = self:KitIcon(ringFrame, "radio-dot", math_max(5, math_floor(sz * 0.44)), "OVERLAY")
    innerDot:SetPoint("CENTER", ringFrame, "CENTER", 0, 0)
    innerDot:Hide()

    local lbl
    if opts.label then
        lbl = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        lbl:SetPoint("LEFT", ringFrame, "RIGHT", 8, 0)
        lbl:SetJustifyH("LEFT")
        lbl:SetText(opts.label)
        lbl:SetTextColor(1, 1, 1, 1)
        self:Reface(lbl, opts.fontSize or 11.5, "")
        btn.label = lbl
    end

    local subFS
    if opts.sublabel and lbl then
        subFS = btn:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        subFS:SetPoint("TOPLEFT", lbl, "BOTTOMLEFT", 0, -2)
        subFS:SetJustifyH("LEFT")
        subFS:SetText(opts.sublabel)
        subFS:SetTextColor(PALETTE.TEXT_SECONDARY[1], PALETTE.TEXT_SECONDARY[2], PALETTE.TEXT_SECONDARY[3], 1)
        self:Reface(subFS, 10.5, "")
        btn.sublabel = subFS
    end

    local function Paint(r, g, b)
        local t = UI.ComputeAccentTiers(r, g, b)
        if selected then
            outerRing:SetVertexColor(t.lr, t.lg, t.lb, 0.95)
            innerDot:SetVertexColor(t.lr, t.lg, t.lb, 1.0)
            innerDot:Show()
            if halo.SetVertexColor then
                halo:SetVertexColor(t.lr, t.lg, t.lb, Clamp(0.30 * t.k, 0.18, 0.42))
            end
            halo:Show()
            if lbl then lbl:SetTextColor(1, 1, 1, 1) end
        else
            local ra = hovered and 0.48 or 0.26
            outerRing:SetVertexColor(1, 1, 1, ra)
            innerDot:Hide()
            halo:Hide()
            if lbl then
                if hovered then
                    lbl:SetTextColor(1, 1, 1, 1)
                else
                    lbl:SetTextColor(0.88, 0.91, 0.96, 1)
                end
            end
        end
    end

    self:TrackColor(Paint)
    Paint(self.theme())

    btn:SetScript("OnEnter", function()
        hovered = true
        Paint(self.theme())
    end)
    btn:SetScript("OnLeave", function()
        hovered = false
        Paint(self.theme())
    end)
    btn:SetScript("OnClick", function()
        selected = true
        Paint(self.theme())
        if opts.set then opts.set(true) end
        if opts.onClick then opts.onClick(btn) end
    end)

    btn.ring = outerRing
    btn.cavity = cavity
    btn.dot = innerDot
    btn.halo = halo
    btn.SetSelected = function(_, v)
        selected = v and true or false
        Paint(self.theme())
    end
    btn.IsSelected = function() return selected end
    btn.Refresh = function()
        if opts.get then selected = opts.get() and true or false end
        Paint(self.theme())
    end
    if opts.tooltip then self:Tooltip(btn, opts.tooltip) end
    return btn
end
PanelMixin.CreateRadioButton = PanelMixin.RadioButton

-- E3 / R4-4: Reusable suite checkbox (recessed #060910 well, 1px crisp border, class ADD checked fill + crisp tick)
-- Shared across all 5 addons, /nemsetup, and /nemaddons; callable as UI.CreateCheckbox(parent, opts) or panel:CreateCheckbox(parent, opts)
local function BuildSuiteCheckbox(panel, parent, opts)
    opts = opts or {}
    local sz = opts.size or 16
    local themeFn = opts.theme or (panel and panel.theme) or function() return 0.62, 0.72, 0.88 end
    local checked = (opts.get and (opts.get() and true or false)) or (opts.checked and true or false) or false
    local hovered = false

    local cb = CreateFrame("CheckButton", opts.name, parent)
    cb:SetHeight(opts.height or math_max(20, sz + 4))
    cb:SetWidth(opts.width or (opts.label and 220 or sz))

    local well = CreateFrame("Frame", nil, cb,
        BackdropTemplateMixin and "BackdropTemplate" or nil)
    well:SetSize(sz, sz)
    well:SetPoint("LEFT", cb, "LEFT", 0, 0)
    ApplyFlatBackdrop(well, PALETTE.BG_WELL, PALETTE.BORDER_INPUT[1],
        PALETTE.BORDER_INPUT[2], PALETTE.BORDER_INPUT[3], PALETTE.BORDER_INPUT[4])
    UI.ApplyRecessedWell(well, { fillColor = PALETTE.BG_WELL })

    local fill = well:CreateTexture(nil, "ARTWORK", nil, 0)
    fill:SetPoint("TOPLEFT", well, "TOPLEFT", 1, -1)
    fill:SetPoint("BOTTOMRIGHT", well, "BOTTOMRIGHT", -1, 1)
    SetAdditiveSafe(fill)
    fill:Hide()

    local tick = well:CreateTexture(nil, "OVERLAY", nil, 1)
    tick:SetSize(math_max(9, sz - 5), math_max(9, sz - 5))
    tick:SetPoint("CENTER", well, "CENTER", 0, 0)
    if tick.SetTexture then tick:SetTexture(KIT_TEXTURE) end
    DisablePixelSnap(tick)
    UI.SetKitCell(tick, "check")
    tick:SetVertexColor(1, 1, 1, 1)
    tick:Hide()

    local lbl
    if opts.label then
        lbl = cb:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        lbl:SetPoint("LEFT", well, "RIGHT", 8, 0)
        lbl:SetJustifyH("LEFT")
        lbl:SetText(opts.label)
        lbl:SetTextColor(1, 1, 1, 1)
        if panel and panel.Reface then panel:Reface(lbl, opts.fontSize or 11.5, "") end
        cb.label = lbl
        cb.Text = lbl
    end

    local function Paint(r, g, b)
        local t = UI.ComputeAccentTiers(r, g, b)
        local isOn = cb:GetChecked() and true or false
        if isOn then
            fill:SetColorTexture(t.r, t.g, t.b, Clamp(0.18 / t.Y, 0.24, 0.44))
            SetAdditiveSafe(fill)
            fill:Show()
            tick:Show()
            if well.SetBackdropBorderColor then
                well:SetBackdropBorderColor(t.lr, t.lg, t.lb, Clamp(0.75, 0.60, 0.95))
            end
        else
            fill:Hide()
            tick:Hide()
            if well.SetBackdropBorderColor then
                if hovered then
                    well:SetBackdropBorderColor(t.lr, t.lg, t.lb, t.strokeAlpha)
                else
                    well:SetBackdropBorderColor(PALETTE.BORDER_INPUT[1], PALETTE.BORDER_INPUT[2],
                        PALETTE.BORDER_INPUT[3], PALETTE.BORDER_INPUT[4])
                end
            end
        end
    end

    if panel and panel.TrackColor then
        panel:TrackColor(Paint)
    end
    cb:SetChecked(checked)
    Paint(themeFn())

    cb:SetScript("OnEnter", function()
        hovered = true
        Paint(themeFn())
    end)
    cb:SetScript("OnLeave", function()
        hovered = false
        Paint(themeFn())
    end)
    cb:SetScript("OnClick", function(s)
        local on = s:GetChecked() and true or false
        Paint(themeFn())
        if opts.set then opts.set(on) end
        if opts.onClick then opts.onClick(s, on) end
    end)

    cb.well = well
    cb.checkFill = fill
    cb.checkTick = tick
    cb.Refresh = function()
        if opts.get then cb:SetChecked(opts.get() and true or false) end
        Paint(themeFn())
    end
    cb.PaintTheme = function(_, r, g, b)
        if r then Paint(r, g, b) else Paint(themeFn()) end
    end
    if opts.tooltip and panel and panel.Tooltip then panel:Tooltip(cb, opts.tooltip) end
    return cb
end

function UI.CreateCheckbox(parent, opts)
    return BuildSuiteCheckbox(nil, parent, opts)
end

function PanelMixin:CreateCheckbox(parent, opts)
    return BuildSuiteCheckbox(self, parent, opts)
end

-- M9: Standardized 18px alert priority chip (CRIT / HIGH / NORM / LOW / VIS)
function PanelMixin:PriorityChip(parent, opts)
    opts = opts or {}
    local bg = opts.bg or { 0.58, 0.64, 0.72, 0.14 }
    local border = opts.border or { 0.58, 0.64, 0.72, 0.34 }
    local color = opts.color or { 0.80, 0.84, 0.90 }

    local chip = CreateFrame("Frame", nil, parent,
        BackdropTemplateMixin and "BackdropTemplate" or nil)
    chip:SetSize(opts.width or 38, 18)
    ApplyFlatBackdrop(chip, bg, border[1], border[2], border[3], border[4] or 0.40)

    local fs = chip:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    fs:SetPoint("CENTER", chip, "CENTER", 0, 0)
    fs:SetText(opts.tag or "")
    fs:SetTextColor(color[1], color[2], color[3], 1)
    self:Reface(fs, 9.5, "")
    chip.label = fs
    return chip
end

-- M9: Clean non-editable horizontal priority reference legend strip (no black input-well border!)
function PanelMixin:PriorityLegendStrip(parent, opts)
    opts = opts or {}
    local barCol = opts.bar or { 0.58, 0.64, 0.72 }
    local titleCol = opts.title or { 0.90, 0.93, 0.97 }

    local col = CreateFrame("Frame", nil, parent,
        BackdropTemplateMixin and "BackdropTemplate" or nil)
    col:SetHeight(opts.height or 38)
    if col.SetBackdrop then
        col:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8" })
        col:SetBackdropColor(1, 1, 1, 0.032)
    end

    local bar = col:CreateTexture(nil, "ARTWORK")
    bar:SetWidth(3)
    bar:SetPoint("TOPLEFT", col, "TOPLEFT", 0, 0)
    bar:SetPoint("BOTTOMLEFT", col, "BOTTOMLEFT", 0, 0)
    bar:SetColorTexture(barCol[1], barCol[2], barCol[3], 1)

    local hFS = col:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    hFS:SetPoint("TOPLEFT", col, "TOPLEFT", 9, -6)
    hFS:SetText(opts.name or "")
    hFS:SetTextColor(titleCol[1], titleCol[2], titleCol[3], 1)
    self:Reface(hFS, 10, "")

    local dFS = col:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    dFS:SetPoint("TOPLEFT", hFS, "BOTTOMLEFT", 0, -3)
    dFS:SetPoint("RIGHT", col, "RIGHT", -6, 0)
    dFS:SetJustifyH("LEFT")
    dFS:SetText(opts.desc or "")
    dFS:SetTextColor(PALETTE.TEXT_SECONDARY[1], PALETTE.TEXT_SECONDARY[2], PALETTE.TEXT_SECONDARY[3], 1)
    self:Reface(dFS, 10, "")

    col.bar = bar
    col.titleFS = hFS
    col.descFS = dFS
    return col
end

function PanelMixin:FillSlider(parent, opts)
    opts = opts or {}
    local minV   = opts.min or 0
    local maxV   = opts.max or 100
    local step   = opts.step or 1
    local boxW   = opts.boxWidth or 46
    local totalW = opts.width or 200
    local barW   = math_max(60, totalW - boxW - 8)

    local frame = CreateFrame("Frame", nil, parent)
    frame:SetSize(totalW, 24)

    local track = CreateFrame("Frame", nil, frame,
        BackdropTemplateMixin and "BackdropTemplate" or nil)
    track:SetSize(barW, 6)
    track:SetPoint("LEFT", frame, "LEFT", 0, 0)
    ApplyFlatBackdrop(track, { 0, 0, 0, 0 }, PALETTE.BORDER_NEUTRAL[1],
        PALETTE.BORDER_NEUTRAL[2], PALETTE.BORDER_NEUTRAL[3], 0.12)
    UI.ApplyRecessedWell(track)

    local fill = track:CreateTexture(nil, "ARTWORK")
    fill:SetPoint("TOPLEFT", track, "TOPLEFT", 1, -1)
    fill:SetPoint("BOTTOMLEFT", track, "BOTTOMLEFT", 1, 1)
    fill:SetWidth(1)

    local slider = CreateFrame("Slider", nil, frame)
    if slider.SetFrameLevel and track.GetFrameLevel then
        slider:SetFrameLevel((track:GetFrameLevel() or 0) + 1)
    end
    slider:SetSize(barW, 18)
    slider:SetPoint("CENTER", track, "CENTER", 0, 0)
    if slider.SetOrientation then slider:SetOrientation("HORIZONTAL") end
    slider:SetMinMaxValues(minV, maxV)
    slider:SetValueStep(step)
    if slider.SetObeyStepOnDrag then slider:SetObeyStepOnDrag(true) end
    slider:EnableMouse(true)

    -- R3-8: Machined slider thumb — 1px class rim + white-silver beveled cap + soft additive nem-glow halo
    local thumb = slider:CreateTexture(nil, "ARTWORK", nil, 2)
    thumb:SetSize(12, 16)
    if slider.SetThumbTexture then slider:SetThumbTexture(thumb) end

    local thumbHalo = slider:CreateTexture(nil, "ARTWORK", nil, 0)
    thumbHalo:SetSize(24, 22)
    thumbHalo:SetPoint("CENTER", thumb, "CENTER", 0, 0)
    if thumbHalo.SetTexture then thumbHalo:SetTexture(GLOW_TEXTURE) end
    SetAdditiveSafe(thumbHalo)
    DisablePixelSnap(thumbHalo)

    local thumbCap = slider:CreateTexture(nil, "OVERLAY", nil, 1)
    thumbCap:SetPoint("TOPLEFT", thumb, "TOPLEFT", 1, -1)
    thumbCap:SetPoint("BOTTOMRIGHT", thumb, "BOTTOMRIGHT", -1, 1)
    SetGradientSafe(thumbCap, "VERTICAL", 0.72, 0.77, 0.85, 1.0, 0.96, 0.98, 1.0, 1.0)

    local thumbBevel = slider:CreateTexture(nil, "OVERLAY", nil, 2)
    thumbBevel:SetPoint("TOPLEFT", thumb, "TOPLEFT", 1, -1)
    thumbBevel:SetPoint("BOTTOMRIGHT", thumb, "BOTTOMRIGHT", -1, 1)
    if thumbBevel.SetTexture then thumbBevel:SetTexture(PLATE_TEXTURE) end
    ApplySlice9(thumbBevel, 4)
    if thumbBevel.SetVertexColor then thumbBevel:SetVertexColor(1, 1, 1, 0.85) end
    DisablePixelSnap(thumbBevel)

    local function PaintSlider(r, g, b)
        local t = UI.ComputeAccentTiers(r, g, b)
        fill:SetColorTexture(t.lr, t.lg, t.lb, 0.90)
        thumb:SetColorTexture(t.lr, t.lg, t.lb, 1.0)
        if thumbHalo.SetVertexColor then
            thumbHalo:SetVertexColor(t.lr, t.lg, t.lb, Clamp(0.38 * t.k, 0.24, 0.54))
        end
    end
    self:TrackColor(PaintSlider)
    PaintSlider(self.theme())

    local box = self:FlatEditBox(frame, {
        width     = boxW,
        height    = 22,
        justify   = "CENTER",
        whiteText = true,
        numeric   = not opts.allowFloat and not opts.suffix,
    })
    box:SetPoint("LEFT", track, "RIGHT", 8, 0)

    local function FormatVal(v)
        if opts.format then return opts.format(v) end
        local s = tostring(math_floor(v + 0.5))
        return opts.suffix and (s .. opts.suffix) or s
    end

    local function UpdateFill(v)
        local span = maxV - minV
        local pct = span > 0 and math_max(0, math_min(1, (v - minV) / span)) or 0
        fill:SetWidth(math_max(1, math_floor((barW - 2) * pct + 0.5)))
    end

    local syncing = false
    local function ApplyValue(v, fireSet)
        v = math_max(minV, math_min(maxV, v))
        if step >= 1 then v = math_floor(v + 0.5) end
        syncing = true
        slider:SetValue(v)
        box:SetText(FormatVal(v))
        UpdateFill(v)
        syncing = false
        if fireSet and opts.set then opts.set(v) end
    end

    slider:SetScript("OnValueChanged", function(_, v)
        if syncing then return end
        ApplyValue(v, true)
    end)
    box:SetScript("OnEnterPressed", function(s)
        local raw = (s:GetText() or ""):gsub("%%", "")
        local n = tonumber(raw)
        if n then ApplyValue(n, true) else box:SetText(FormatVal(slider:GetValue())) end
        s:ClearFocus()
    end)
    box:SetScript("OnEditFocusLost", function(s)
        local raw = (s:GetText() or ""):gsub("%%", "")
        local n = tonumber(raw)
        if n then ApplyValue(n, true) else box:SetText(FormatVal(slider:GetValue())) end
    end)
    box:SetScript("OnEscapePressed", function(s)
        box:SetText(FormatVal(slider:GetValue()))
        s:ClearFocus()
    end)

    local initVal = opts.get and opts.get() or minV
    ApplyValue(initVal, false)

    frame.slider = slider
    frame.editBox = box
    frame.thumb = thumb
    frame.thumbCap = thumbCap
    frame.thumbBevel = thumbBevel
    frame.thumbHalo = thumbHalo
    frame.Refresh = function()
        ApplyValue(opts.get and opts.get() or minV, false)
    end
    return frame
end

function PanelMixin:Card(parent, opts)
    opts = opts or {}
    local card = CreateFrame("Frame", nil, parent,
        BackdropTemplateMixin and "BackdropTemplate" or nil)
    if opts.width then card:SetWidth(opts.width) end
    if opts.height then card:SetHeight(opts.height) end
    -- E1: 100% opaque S2 card (#141D2E) + 6px 9-slice drop shadow (nem-shadow @ 0.50) + 1px top specular catchlight
    ApplyFlatBackdrop(card, { 0, 0, 0, 0 }, 0, 0, 0, 0)
    UI.ApplyMachinedPlate(card, opts.fillColor or PALETTE.BG_CARD)

    local cardShadow = AttachDropShadow(card, 6)
    if cardShadow and cardShadow.SetVertexColor then
        cardShadow:SetVertexColor(1, 1, 1, 0.50)
    end
    card.dropShadow = cardShadow

    local topCatchlight = card:CreateTexture(nil, "ARTWORK", nil, 3)
    topCatchlight:SetHeight(1)
    topCatchlight:SetPoint("TOPLEFT", card, "TOPLEFT", 1, -1)
    topCatchlight:SetPoint("TOPRIGHT", card, "TOPRIGHT", -1, -1)
    topCatchlight:SetColorTexture(PALETTE.HIGHLIGHT_TOP[1], PALETTE.HIGHLIGHT_TOP[2],
        PALETTE.HIGHLIGHT_TOP[3], PALETTE.HIGHLIGHT_TOP[4])
    card.topCatchlight = topCatchlight

    local padTop = opts.padTop or 14
    local padBottom = opts.padBottom or 14
    local headerH = 0
    if opts.title then
        -- E3: 28px integrated machined card header strip (#1A253B -> #141D2E + 1px divider + 170x28 horizontal class ADD bleed)
        headerH = 28
        local head = CreateFrame("Frame", nil, card)
        head:SetHeight(headerH)
        head:SetPoint("TOPLEFT", card, "TOPLEFT", 1, -1)
        head:SetPoint("TOPRIGHT", card, "TOPRIGHT", -1, -1)

        local headerStrip = head:CreateTexture(nil, "BACKGROUND", nil, 1)
        headerStrip:SetAllPoints(true)
        SetGradientSafe(headerStrip, "VERTICAL",
            PALETTE.BG_CARD[1],        PALETTE.BG_CARD[2],        PALETTE.BG_CARD[3],        1.00,
            PALETTE.BG_CARD_HEADER[1], PALETTE.BG_CARD_HEADER[2], PALETTE.BG_CARD_HEADER[3], 1.00)
        card.headerStrip = headerStrip

        local headerBleed = head:CreateTexture(nil, "ARTWORK", nil, 0)
        headerBleed:SetSize(170, headerH)
        headerBleed:SetPoint("TOPLEFT", head, "TOPLEFT", 2, 0)
        SetAdditiveSafe(headerBleed)
        card.headerBleed = headerBleed

        local tick = head:CreateTexture(nil, "ARTWORK", nil, 2)
        tick:SetWidth(2)
        tick:SetPoint("TOPLEFT", head, "TOPLEFT", 0, 0)
        tick:SetPoint("BOTTOMLEFT", head, "BOTTOMLEFT", 0, 1)

        local titleFS = head:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        titleFS:SetPoint("LEFT", tick, "RIGHT", 10, 0)
        self:Reface(titleFS, 11, "")
        titleFS:SetText(string_upper(opts.title))
        card.titleFS = titleFS
        card.titleTick = tick

        local function PaintHeader(r, g, b)
            local t = UI.ComputeAccentTiers(r, g, b)
            tick:SetColorTexture(t.lr, t.lg, t.lb, 1)
            titleFS:SetTextColor(t.accentText[1], t.accentText[2], t.accentText[3], 1)
            SetGradientSafe(headerBleed, "HORIZONTAL",
                t.r, t.g, t.b, t.cardBleedA,
                t.r, t.g, t.b, 0)
            SetAdditiveSafe(headerBleed)
        end
        self:TrackColor(PaintHeader)
        PaintHeader(self.theme())

        if opts.subtitle then
            local subFS = head:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
            subFS:SetPoint("RIGHT", head, "RIGHT", -12, 0)
            self:Reface(subFS, 10, "")
            subFS:SetText(opts.subtitle)
            subFS:SetTextColor(PALETTE.TEXT_SECONDARY[1], PALETTE.TEXT_SECONDARY[2], PALETTE.TEXT_SECONDARY[3], 1)
            card.subtitleFS = subFS
        end

        local div = head:CreateTexture(nil, "ARTWORK", nil, 2)
        div:SetHeight(1)
        div:SetPoint("BOTTOMLEFT", head, "BOTTOMLEFT", 0, 0)
        div:SetPoint("BOTTOMRIGHT", head, "BOTTOMRIGHT", 0, 0)
        div:SetColorTexture(1, 1, 1, 0.08)
        card.headerDivider = div
    end

    -- M10 / E4: Full-width sparse cards spanning the content bay while keeping form controls capped at maxWidth (e.g. 560px) inside
    local bodyTop = opts.title and (headerH + 10) or padTop
    local body = CreateFrame("Frame", nil, card)
    body:SetPoint("TOPLEFT", card, "TOPLEFT", 12, -bodyTop)
    if opts.maxWidth then
        body:SetPoint("BOTTOMLEFT", card, "BOTTOMLEFT", 12, padBottom)
        local maxBodyW = opts.maxWidth
        local function SyncFullCardAndBoundedBody()
            local pw = parent and parent.GetWidth and parent:GetWidth() or 0
            local cardW = (pw and pw > 1) and pw or math_max(maxBodyW + 24, 584)
            card:SetWidth(cardW)
            body:SetWidth(math_min(math_max(120, cardW - 24), maxBodyW))
        end
        SyncFullCardAndBoundedBody()
        if parent and parent.HookScript then
            parent:HookScript("OnSizeChanged", SyncFullCardAndBoundedBody)
        end
    else
        body:SetPoint("BOTTOMRIGHT", card, "BOTTOMRIGHT", -12, padBottom)
    end
    card.body = body
    card.headerHeight = bodyTop
    card.bottomPadding = padBottom
    card.FitHeight = function(s, bodyH)
        local h = bodyTop + math_max(0, bodyH or 0) + padBottom
        s:SetHeight(h)
        return h
    end

    return card
end

-- ============================================================
-- Layout — shared column grid + vertical cursor + row builders
-- ============================================================
UI.GRID = {
    CHECK_X     = 8,
    CHECK_INSET = 4,
    LABEL_X     = 40,
    CONTROL_X   = 225,
    CONTROL_W   = 218,
    SWATCH_X    = 38,
    COLOR_LBL_X = 62,
    ROW_LABELED = 38,
    ROW_CHECK   = 32,
    ROW_SOUND   = 36,
    ROW_COLOR   = 25,
    SEC_BEFORE  = 6,
    SEC_AFTER   = 30,
    TOP_PAD     = 12,
    BOTTOM_PAD  = 14,
}

local LayoutMixin = {}
local Layout_meta = { __index = LayoutMixin }

function PanelMixin:Layout(tab)
    local lay = setmetatable({}, Layout_meta)
    lay.panel   = self
    lay.tab     = tab
    lay.content = tab.content
    lay.y       = -UI.GRID.TOP_PAD
    lay.widgets = {}
    return lay
end

function LayoutMixin:_add(w)
    self.widgets[#self.widgets + 1] = w
    return w
end

function LayoutMixin:Reset()
    for _, w in ipairs(self.widgets) do if w.Hide then w:Hide() end end
    wipe(self.widgets)
    self.y = -UI.GRID.TOP_PAD
end

function LayoutMixin:Finish()
    self.tab.scroll:SetContentHeight(-self.y + UI.GRID.BOTTOM_PAD)
end

function LayoutMixin:_label(ctrl, text)
    local G = UI.GRID
    local l = self.content:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    l:SetPoint("LEFT", ctrl, "LEFT", G.CHECK_X + G.CHECK_INSET - G.CONTROL_X, 0)
    l:SetText(text)
    self.panel:Reface(l)
    l:SetTextColor(1, 1, 1)
    return self:_add(l)
end

function LayoutMixin:Section(title)
    local G = UI.GRID
    self.y = self.y - G.SEC_BEFORE
    local sec = self.panel:Section(self.content, title)
    sec:ClearAllPoints()
    sec:SetPoint("TOPLEFT",  self.content, "TOPLEFT",   4, self.y)
    sec:SetPoint("TOPRIGHT", self.content, "TOPRIGHT", -4, self.y)
    self:_add(sec)
    self.y = self.y - G.SEC_AFTER
    return sec
end

function LayoutMixin:Checkbox(opts)
    local G = UI.GRID
    local cb = self.panel:Checkbox(self.content, opts)
    cb:SetPoint("TOPLEFT", self.content, "TOPLEFT", G.CHECK_X, self.y)
    -- Template text can disappear inside scroll content.
    cb.Text:SetText("")
    local lbl = self.content:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    lbl:SetPoint("LEFT", cb, "LEFT", G.LABEL_X - G.CHECK_X, 0)
    lbl:SetText(opts.label)
    self.panel:Reface(lbl); lbl:SetTextColor(1, 1, 1)
    self:_add(cb); self:_add(lbl)
    self.y = self.y - G.ROW_CHECK
    return cb
end

function LayoutMixin:Dropdown(opts)
    local G = UI.GRID
    local dd = CreateFrame("DropdownButton", opts.name, self.content, "WowStyle1DropdownTemplate")
    dd:SetPoint("TOPLEFT", self.content, "TOPLEFT", G.CONTROL_X, self.y)
    dd:SetWidth(opts.width or G.CONTROL_W)
    if opts.label then self:_label(dd, opts.label) end
    self:_add(dd)
    self.y = self.y - G.ROW_LABELED
    return dd
end

function LayoutMixin:Slider(opts)
    local G = UI.GRID
    opts.inline = true
    opts.width  = (opts.width or G.CONTROL_W) + 56
    local label = opts.label
    opts.label  = nil
    local fr = self.panel:Slider(self.content, opts)
    fr:SetPoint("TOPLEFT", self.content, "TOPLEFT", G.CONTROL_X, self.y)
    if label then self:_label(fr, label) end
    self:_add(fr)
    self.y = self.y - G.ROW_LABELED
    return fr
end

function LayoutMixin:SoundRow(opts)
    local G = UI.GRID
    local cb = CreateFrame("CheckButton", nil, self.content, "UICheckButtonTemplate")
    cb:SetPoint("TOPLEFT", self.content, "TOPLEFT", G.CHECK_X, self.y)
    cb:SetChecked(opts.getEnabled())
    cb.Refresh = function() cb:SetChecked(opts.getEnabled()) end
    cb:SetScript("OnClick", function(s) opts.setEnabled(s:GetChecked() and true or false) end)
    cb.Text:SetText("")
    self:_add(cb)

    local lbl = self.content:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    lbl:SetPoint("LEFT", cb, "LEFT", G.LABEL_X - G.CHECK_X, 0)
    lbl:SetText(opts.label)
    self.panel:Reface(lbl); lbl:SetTextColor(1, 1, 1); self:_add(lbl)

    local dd = CreateFrame("DropdownButton", nil, self.content, "WowStyle1DropdownTemplate")
    dd:SetPoint("LEFT", cb, "LEFT", G.CONTROL_X - G.CHECK_X, 0)
    dd:SetWidth(opts.width or G.CONTROL_W)
    self:_add(dd)

    local preview = CreateFrame("Button", nil, self.content, "UIPanelButtonTemplate")
    preview:SetSize(64, 20)
    preview:SetPoint("LEFT", dd, "RIGHT", 6, 0)
    preview:SetText(opts.previewText or "")
    self.panel:Reface(preview:GetFontString())
    if opts.onPreview then preview:SetScript("OnClick", opts.onPreview) end
    self:_add(preview)

    self.y = self.y - G.ROW_SOUND
    return cb, dd, preview, lbl
end

function LayoutMixin:ColorRow(opts)
    local G = UI.GRID
    local cb = CreateFrame("CheckButton", nil, self.content, "UICheckButtonTemplate")
    cb:SetPoint("TOPLEFT", self.content, "TOPLEFT", G.CHECK_X, self.y)
    cb:SetChecked(opts.getEnabled())
    cb.Refresh = function() cb:SetChecked(opts.getEnabled()) end
    cb:SetScript("OnClick", function(s) opts.setEnabled(s:GetChecked() and true or false) end)
    cb.Text:SetText("")
    self:_add(cb)

    if opts.color then
        local sw = self.panel:ColorSwatch(self.content, opts.color)
        sw:SetPoint("LEFT", cb, "LEFT", G.SWATCH_X - G.CHECK_X, 0)
        self:_add(sw)
    end

    local lbl = self.content:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    lbl:SetPoint("LEFT", cb, "LEFT", G.COLOR_LBL_X - G.CHECK_X, 0)
    lbl:SetWidth(G.CONTROL_X - G.COLOR_LBL_X - 8); lbl:SetJustifyH("LEFT")
    lbl:SetText(opts.label)
    self.panel:Reface(lbl); lbl:SetTextColor(1, 1, 1); self:_add(lbl)

    local eb = opts.makeEdit(self.content, G.CONTROL_W - 5, 20, opts.maxLetters or 80)
    eb:SetPoint("TOPLEFT", self.content, "TOPLEFT", G.CONTROL_X + 5, self.y - 3)
    self:_add(eb)

    self.y = self.y - G.ROW_COLOR
    return cb, eb, lbl
end

-- ============================================================
-- Profiles tab (drop-in; needs a ProfileDB manager + optional serializer)
-- ============================================================
local PROFILE_POPUP = "NEMFRAMEWORK_PROFILE_CONFIRM"
if not StaticPopupDialogs[PROFILE_POPUP] then
    StaticPopupDialogs[PROFILE_POPUP] = {
        text = "%s", button1 = YES, button2 = NO,
        OnAccept = function(self) local d = self.data; if d and d.onAccept then d.onAccept() end end,
        timeout = 0, whileDead = true, hideOnEscape = true, showAlert = true,
    }
end

function PanelMixin:Confirm(msg, onAccept)
    StaticPopup_Show(PROFILE_POPUP, msg, nil, { onAccept = onAccept })
end

function PanelMixin:BuildProfilesTab(tab, opts)
    local content = tab.content
    local mgr     = opts.mgr
    local T       = opts.text or {}
    local reload  = opts.reload or ReloadUI

    local function Confirm(msg, onAccept)
        StaticPopup_Show(PROFILE_POPUP, msg, nil, { onAccept = onAccept })
    end

    if self.floating then
        local LCOL, RCOL = 2, 152
        local profCard = self:Card(content, {
            title    = T.profilesTitle or "Profiles",
            maxWidth = 560,
        })
        profCard:SetPoint("TOPLEFT", content, "TOPLEFT", 0, 0)

        local pb = profCard.body
        local function WhiteLbl(txt, y)
            local l = pb:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
            l:SetPoint("TOPLEFT", pb, "TOPLEFT", LCOL, y)
            l:SetText(txt)
            l:SetTextColor(1, 1, 1, 1)
            self:Reface(l, 12, "")
            return l
        end

        -- M9: normalize trailing colon on Current Profile label
        local curLabel = T.current or "Current Profile"
        if type(curLabel) == "string" then curLabel = curLabel:gsub(":%s*$", "") end
        local selectPh = T.selectPlaceholder or "Select…"

        local py = -4
        WhiteLbl(curLabel, py)
        local curVal = pb:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        curVal:SetPoint("TOPLEFT", pb, "TOPLEFT", RCOL, py)
        curVal:SetText(mgr:ActiveName())
        self:Reface(curVal, 12, "")
        curVal:SetTextColor(1, 1, 1, 1)
        py = py - 28

        WhiteLbl(T.new or "New Profile", py)
        local newBox = self:FlatEditBox(pb, {
            width = 220, height = 24, maxLetters = 40, whiteText = true,
            placeholder = T.newPlaceholder or "Profile name…",
        })
        newBox:SetPoint("TOPLEFT", pb, "TOPLEFT", RCOL, py + 4)
        local function doAdd()
            local name = newBox:GetText()
            local created, normalized = mgr:Create(name)
            if created and mgr:SetActive(normalized) then reload() end
        end
        newBox:SetScript("OnEnterPressed", function(s) s:ClearFocus(); doAdd() end)
        newBox:SetScript("OnEscapePressed", function(s) s:SetText(""); s:ClearFocus() end)
        local addLabel = T.add or "Add"
        local addBtn = self:FlatButton(pb, { text = addLabel, width = 76, height = 24, onClick = doAdd })
        addBtn:SetPoint("LEFT", newBox, "RIGHT", 8, 0)
        py = py - 32

        local function FlatDropdownRow(labelText, placeholder, itemsFn, getActive, onPick)
            WhiteLbl(labelText, py)
            local dd = self:FlatDropdown(pb, {
                width           = 220,
                height          = 24,
                placeholder     = placeholder,
                keepPlaceholder = not getActive,
                itemsFn         = function()
                    local out = {}
                    for _, name in ipairs(itemsFn()) do
                        out[#out + 1] = { text = name, value = name }
                    end
                    return out
                end,
                get             = getActive,
                onSelect        = function(name, widget) onPick(name, widget) end,
            })
            dd:SetPoint("TOPLEFT", pb, "TOPLEFT", RCOL, py + 4)
            py = py - 32
            return dd
        end

        FlatDropdownRow(T.existing or "Existing Profiles", mgr:ActiveName(),
            function() return mgr:List() end,
            function() return mgr:ActiveName() end,
            function(name) if name ~= mgr:ActiveName() then mgr:SetActive(name); reload() end end)

        FlatDropdownRow(T.copyFrom or "Copy From", selectPh,
            function() return mgr:Others() end,
            nil,
            function(name)
                Confirm(string.format(T.confirmCopy or "Overwrite the active profile with \"%s\"?", name),
                    function() if mgr:CopyFrom(name) then reload() end end)
            end)

        FlatDropdownRow(T.delete or "Delete a Profile", selectPh,
            function() return mgr:Others() end,
            nil,
            function(name, dd)
                Confirm(string.format(T.confirmDelete or "Delete the profile \"%s\"?", name),
                    function() mgr:Delete(name); dd:GenerateMenu() end)
            end)

        -- M10: fit card tightly to its 5 rows (14px top / 14px bottom, zero 40px slack)
        local profH = profCard:FitHeight(-py)
        local totalH = profH + 10

        if UI.HasSerializer() and opts.wrap and opts.unwrap then
            local ioCard = self:Card(content, {
                title    = T.importExportTitle or "Import / Export",
                subtitle = T.importExportSubtitle or "Share or paste a Nem profile string",
                maxWidth = 560,
            })
            ioCard:SetPoint("TOPLEFT", profCard, "BOTTOMLEFT", 0, -10)
            local ib = ioCard.body

            -- Recessed S-1 well (nem-well.tga) multi-line import/export box
            local sfWrap = CreateFrame("Frame", nil, ib,
                BackdropTemplateMixin and "BackdropTemplate" or nil)
            sfWrap:SetPoint("TOPLEFT", ib, "TOPLEFT", 0, 0)
            sfWrap:SetPoint("TOPRIGHT", ib, "TOPRIGHT", 0, 0)
            sfWrap:SetHeight(64)
            ApplyFlatBackdrop(sfWrap, { 0, 0, 0, 0 }, PALETTE.BORDER_INPUT[1],
                PALETTE.BORDER_INPUT[2], PALETTE.BORDER_INPUT[3], PALETTE.BORDER_INPUT[4])
            UI.ApplyRecessedWell(sfWrap)
            sfWrap:EnableMouse(true)

            local sf = CreateFrame("ScrollFrame", nil, sfWrap)
            sf:SetPoint("TOPLEFT", sfWrap, "TOPLEFT", 6, -6)
            sf:SetPoint("BOTTOMRIGHT", sfWrap, "BOTTOMRIGHT", -6, 6)
            sf:SetClipsChildren(true)

            local box = CreateFrame("EditBox", nil, sf)
            box:SetMultiLine(true)
            box:SetAutoFocus(false)
            box:SetMaxLetters(0)
            box:SetWidth(516)
            box:SetHeight(52)
            box:SetFontObject("ChatFontSmall")
            self:Reface(box, 11, "")
            box:SetTextColor(1, 1, 1, 1)
            if sf.SetScrollChild then sf:SetScrollChild(box) end

            local phFS = sfWrap:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
            phFS:SetPoint("TOPLEFT", sfWrap, "TOPLEFT", 8, -8)
            phFS:SetPoint("TOPRIGHT", sfWrap, "TOPRIGHT", -8, -8)
            phFS:SetJustifyH("LEFT")
            phFS:SetText(T.importPlaceholder or "Paste a Nem profile string here to import, or click Export...")
            phFS:SetTextColor(PALETTE.TEXT_MUTED[1], PALETTE.TEXT_MUTED[2], PALETTE.TEXT_MUTED[3], 0.90)
            self:Reface(phFS, 11, "")

            local function SyncPlaceholder()
                local txt = box:GetText()
                phFS:SetShown(not txt or txt == "")
            end

            local ioFocused = false
            local function PaintWellBorder(r, g, b)
                if not sfWrap.SetBackdropBorderColor then return end
                if ioFocused then
                    local t = UI.ComputeAccentTiers(r, g, b)
                    sfWrap:SetBackdropBorderColor(t.lr, t.lg, t.lb, t.strokeAlpha)
                else
                    sfWrap:SetBackdropBorderColor(PALETTE.BORDER_INPUT[1], PALETTE.BORDER_INPUT[2],
                        PALETTE.BORDER_INPUT[3], PALETTE.BORDER_INPUT[4])
                end
            end
            self:TrackColor(PaintWellBorder)

            sfWrap:SetScript("OnMouseDown", function() box:SetFocus() end)
            sfWrap:SetScript("OnSizeChanged", function(_, w)
                if w and w > 20 then box:SetWidth(w - 16) end
            end)
            sf:EnableMouseWheel(true)
            sf:SetScript("OnMouseWheel", function(s, d)
                if s.GetVerticalScroll and s.SetVerticalScroll and s.GetVerticalScrollRange then
                    local cur = s:GetVerticalScroll() or 0
                    local rng = s:GetVerticalScrollRange() or 0
                    s:SetVerticalScroll(Clamp(cur - d * 24, 0, rng))
                end
            end)
            box:SetScript("OnEditFocusGained", function()
                ioFocused = true
                PaintWellBorder(self.theme())
            end)
            box:SetScript("OnEditFocusLost", function()
                ioFocused = false
                PaintWellBorder(self.theme())
                SyncPlaceholder()
            end)
            box:SetScript("OnEscapePressed", function(s) s:ClearFocus() end)
            box:SetScript("OnTextChanged", function() SyncPlaceholder() end)
            SyncPlaceholder()

            local statusFS = ib:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
            statusFS:SetPoint("TOPLEFT", sfWrap, "BOTTOMLEFT", 2, -40)
            statusFS:SetTextColor(PALETTE.TEXT_SECONDARY[1], PALETTE.TEXT_SECONDARY[2], PALETTE.TEXT_SECONDARY[3], 1)
            self:Reface(statusFS, 11, "")
            statusFS:SetText("")

            -- Equal button weights on Export & Import across all 5 addons
            local exportLabel = T.export or "Export"
            local exportBtn = self:FlatButton(ib, {
                text = exportLabel, width = 115, height = 24, variant = "default",
                onClick = function()
                    local str = UI.Encode(opts.wrap(mgr:ActiveTable()))
                    box:SetText(str or ""); box:HighlightText(); box:SetFocus()
                    SyncPlaceholder()
                    statusFS:SetText(T.exported or "")
                end,
            })
            exportBtn:SetPoint("TOPLEFT", sfWrap, "BOTTOMLEFT", 0, -10)

            local importLabel = T.import or "Import"
            local importBtn = self:FlatButton(ib, {
                text = importLabel, width = 115, height = 24, variant = "default",
                onClick = function()
                    local decoded = UI.Decode(box:GetText())
                    if not decoded then statusFS:SetText(T.invalid or ""); return end
                    local inner = opts.unwrap(decoded)
                    if not inner then statusFS:SetText(T.notMine or ""); return end
                    Confirm(T.confirmImport or "Overwrite the active profile with the imported settings?",
                        function()
                            if mgr:Overwrite(inner) then statusFS:SetText(T.imported or ""); reload() end
                        end)
                end,
            })
            importBtn:SetPoint("LEFT", exportBtn, "RIGHT", 8, 0)

            local copiedFS = ib:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            copiedFS:SetPoint("LEFT", importBtn, "RIGHT", 12, 0)
            copiedFS:SetText("|cff33ff66" .. (T.copied or "Copied!") .. "|r")
            self:Reface(copiedFS, 11, "OUTLINE")
            copiedFS:Hide()
            local copiedAG
            if copiedFS.CreateAnimationGroup then
                copiedAG = copiedFS:CreateAnimationGroup()
                local fade = copiedAG:CreateAnimation("Alpha")
                if fade then
                    fade:SetFromAlpha(1); fade:SetToAlpha(0)
                    fade:SetStartDelay(0.6); fade:SetDuration(0.8)
                end
                copiedAG:SetScript("OnFinished", function()
                    copiedFS:Hide()
                    if copiedFS.SetAlpha then copiedFS:SetAlpha(1) end
                end)
            end
            if box and box.HookScript then
                box:HookScript("OnKeyDown", function(_, key)
                    local isCtrl = rawget(_G, "IsControlKeyDown")
                    if isCtrl and isCtrl() and (key == "C" or key == "c") then
                        if copiedAG then copiedAG:Stop() end
                        if copiedFS.SetAlpha then copiedFS:SetAlpha(1) end
                        copiedFS:Show()
                        if copiedAG then copiedAG:Play() end
                    end
                end)
            end

            local ioH = ioCard:FitHeight(106)
            totalH = totalH + ioH + 10
        end

        tab.scroll:SetContentHeight(totalH)
        self:RefreshTheme()
        return
    end

    local LCOL, RCOL = 16, 170

    local function WhiteLabel(text, x, y)
        local l = content:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        l:SetPoint("TOPLEFT", content, "TOPLEFT", x, y)
        l:SetText(text); l:SetTextColor(1, 1, 1); self:Reface(l)
        return l
    end

    local y = -16

    WhiteLabel(T.current or "Current Profile:", LCOL, y)
    local curVal = content:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    curVal:SetPoint("TOPLEFT", content, "TOPLEFT", RCOL, y)
    curVal:SetText(mgr:ActiveName()); self:Reface(curVal); self:Track(curVal, "fs", 1)
    y = y - 40

    WhiteLabel(T.new or "New Profile", LCOL, y)
    local newBox = CreateFrame("EditBox", nil, content, "InputBoxTemplate")
    newBox:SetSize(214, 20); newBox:SetAutoFocus(false); newBox:SetMaxLetters(40)
    newBox:SetFontObject("GameFontHighlight"); self:Reface(newBox); self:Track(newBox, "fs", 1)
    newBox:SetPoint("TOPLEFT", content, "TOPLEFT", RCOL + 6, y + 2)
    local function doAdd()
        local name = newBox:GetText()
        local created, normalized = mgr:Create(name)
        if created and mgr:SetActive(normalized) then reload() end
    end
    newBox:SetScript("OnEnterPressed", function(s) s:ClearFocus(); doAdd() end)
    newBox:SetScript("OnEscapePressed", function(s) s:SetText(""); s:ClearFocus() end)
    local addBtn = self:Button(content, { text = T.add or "Add", width = 80, onClick = doAdd })
    addBtn:SetPoint("LEFT", newBox, "RIGHT", 8, 0)
    y = y - 40

    local function DropdownRow(labelText, placeholder, itemsFn, onPick)
        WhiteLabel(labelText, LCOL, y)
        local dd = CreateFrame("DropdownButton", nil, content, "WowStyle1DropdownTemplate")
        dd:SetPoint("TOPLEFT", content, "TOPLEFT", RCOL, y + 4)
        dd:SetWidth(220)
        dd:SetDefaultText(placeholder)
        dd:SetupMenu(function(_, root)
            for _, name in ipairs(itemsFn()) do
                local n = name
                root:CreateButton(n, function() onPick(n, dd) end)
            end
        end)
        y = y - 36
        return dd
    end

    DropdownRow(T.existing or "Existing Profiles", mgr:ActiveName(),
        function() return mgr:List() end,
        function(name) if name ~= mgr:ActiveName() then mgr:SetActive(name); reload() end end)

    DropdownRow(T.copyFrom or "Copy From", T.copyFrom or "Copy From",
        function() return mgr:Others() end,
        function(name)
            Confirm(string.format(T.confirmCopy or "Overwrite the active profile with \"%s\"?", name),
                function() if mgr:CopyFrom(name) then reload() end end)
        end)

    DropdownRow(T.delete or "Delete a Profile", T.delete or "Delete a Profile",
        function() return mgr:Others() end,
        function(name, dd)
            Confirm(string.format(T.confirmDelete or "Delete the profile \"%s\"?", name),
                function() mgr:Delete(name); dd:GenerateMenu() end)
        end)
    y = y - 8

    if UI.HasSerializer() and opts.wrap and opts.unwrap then
        local statusFS = content:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")

        local sf = CreateFrame("ScrollFrame", nil, content, "InputScrollFrameTemplate")
        sf:SetPoint("TOPLEFT", content, "TOPLEFT", LCOL + 5, y - 36)
        sf:SetSize(420, 90)
        if sf.CharCount then sf.CharCount:Hide() end
        local box = sf.EditBox
        box:SetMaxLetters(0); box:SetWidth(410); box:SetFontObject("ChatFontSmall")

        local exportBtn = self:Button(content, { text = T.export or "Export", width = 125,
            onClick = function()
                local str = UI.Encode(opts.wrap(mgr:ActiveTable()))
                box:SetText(str or ""); box:HighlightText(); box:SetFocus()
                statusFS:SetText(T.exported or "")
            end })
        exportBtn:SetPoint("TOPLEFT", content, "TOPLEFT", LCOL, y)

        local importBtn = self:Button(content, { text = T.import or "Import", width = 125,
            onClick = function()
                local decoded = UI.Decode(box:GetText())
                if not decoded then statusFS:SetText(T.invalid or ""); return end
                local inner = opts.unwrap(decoded)
                if not inner then statusFS:SetText(T.notMine or ""); return end
                Confirm(T.confirmImport or "Overwrite the active profile with the imported settings?",
                    function()
                        if mgr:Overwrite(inner) then statusFS:SetText(T.imported or ""); reload() end
                    end)
            end })
        importBtn:SetPoint("LEFT", exportBtn, "RIGHT", 10, 0)

        statusFS:SetPoint("TOPLEFT", sf, "BOTTOMLEFT", 4, -8)
        statusFS:SetText("")
        y = y - 36 - 90 - 26
    end

    tab.scroll:SetContentHeight(-y + 20)
    self:RefreshTheme()
end

-- ============================================================
-- Bottom Buttons
-- ============================================================
-- Translated labels run well past the old fixed width, so each button is measured and
-- grown to fit its own text, then the whole row is re-centred on the real total.
local BUTTON_MIN_W, BUTTON_PAD, BUTTON_GAP, BUTTON_EDGE = 125, 20, 10, 20

function PanelMixin:LayoutButtons()
    if self.floating then
        local lx = 12
        local rightBtns = {}
        for _, btn in ipairs(self.buttons) do
            local fs = btn.GetFontString and btn:GetFontString() or btn.label
            local w = math_max(92, (fs and fs:GetStringWidth() or 72) + 22)
            btn:SetWidth(w)
            btn:ClearAllPoints()
            if btn.def and btn.def.align == "right" then
                rightBtns[#rightBtns + 1] = btn
            else
                btn:SetPoint("LEFT", self.footerBar, "LEFT", lx, 0)
                lx = lx + w + 8
            end
        end
        -- R4-3: Reserve fixed 64px right-aligned version slot so Restore Defaults never shifts across addons
        local verSlotW = self.versionFS and 64 or 0
        local rx = -(24 + verSlotW + (verSlotW > 0 and 12 or 0))
        for i = #rightBtns, 1, -1 do
            local btn = rightBtns[i]
            btn:SetPoint("RIGHT", self.footerBar, "RIGHT", rx, 0)
            rx = rx - btn:GetWidth() - 8
        end
        return
    end

    local total = 0
    for i, btn in ipairs(self.buttons) do
        btn:SetWidth(math_max(BUTTON_MIN_W, btn:GetFontString():GetStringWidth() + BUTTON_PAD))
        total = total + btn:GetWidth() + (i > 1 and BUTTON_GAP or 0)
    end

    -- The version label sits on this same line at the bottom right, so the row is centred on
    -- the space that label is not using rather than on the panel. That leaves the longer
    -- translations their full wording instead of making them fit a symmetric centre. Width
    -- is zero until the panel is shown, in which case a plain centre is the best guess.
    local x, width = -total / 2, self.root:GetWidth() or 0
    if width > 0 then
        local left  = -width / 2 + BUTTON_EDGE
        local right =  width / 2 - BUTTON_EDGE
            - (self.versionFS and (self.versionFS:GetStringWidth() + BUTTON_GAP) or 0)
        x = math_max(left, (left + right) / 2 - total / 2)
    end

    for _, btn in ipairs(self.buttons) do
        btn:SetPoint("BOTTOM", self.root, "BOTTOM", x + btn:GetWidth() / 2, 12)
        x = x + btn:GetWidth() + BUTTON_GAP
    end
end

function PanelMixin:SetButtons(list)
    if self.floating then
        for i, def in ipairs(list) do
            local btn = self:FlatButton(self.footerBar, {
                text     = def.text,
                height   = 26,
                variant  = def.variant or "default",
                onClick  = def.onClick,
                fontSize = 11,
            })
            btn.def = def
            self.buttons[i] = btn
            hooksecurefunc(btn, "SetText", function() self:LayoutButtons() end)
        end
        self:LayoutButtons()
        self.root:HookScript("OnShow", function() self:LayoutButtons() end)
        return
    end

    for i, def in ipairs(list) do
        local btn = CreateFrame("Button", nil, self.root, "UIPanelButtonTemplate")
        btn:SetHeight(26)
        btn:SetText(def.text)
        -- Reface before measuring: the panel font is wider than the button default, and a
        -- width measured against the wrong font is the overflow this is meant to prevent.
        self:Reface(btn:GetFontString())
        btn:SetScript("OnClick", def.onClick)
        btn.def = def
        self.buttons[i] = btn
        -- A button's label can change after it is built (Test/Stop Test, Lock/Unlock), and
        -- callers do that with a direct SetText rather than through RefreshButtons. Hooking
        -- the resize onto SetText keeps the row correct whichever route the caller takes.
        hooksecurefunc(btn, "SetText", function() self:LayoutButtons() end)
    end
    self:LayoutButtons()
    -- The panel has no width until Settings sizes and shows it, and the row is placed
    -- relative to that width, so it is laid out again once there is a real one.
    self.root:HookScript("OnShow", function() self:LayoutButtons() end)
end

function PanelMixin:RefreshButtons()
    for _, btn in ipairs(self.buttons) do
        if btn.def.getText then btn:SetText(btn.def.getText()) end
    end
end

function PanelMixin:Mark()
    return #self._fs, #self._boxes
end

function PanelMixin:Rewind(nfs, nboxes)
    for i = #self._fs, nfs + 1, -1 do self._fs[i] = nil end
    for i = #self._boxes, nboxes + 1, -1 do self._boxes[i] = nil end
end

local function BuildSettingsStub(P)
    local opts = P._opts or {}
    local stub = CreateFrame("Frame", opts.frameName and (opts.frameName .. "SettingsStub") or nil, UIParent)
    stub.name = opts.name

    local card = CreateFrame("Frame", nil, stub,
        BackdropTemplateMixin and "BackdropTemplate" or nil)
    card:SetSize(460, 270)
    card:SetPoint("CENTER", stub, "CENTER", 0, 10)
    ApplyFlatBackdrop(card, { 0, 0, 0, 0 }, 0, 0, 0, 0)
    UI.ApplyMachinedPlate(card, PALETTE.BG_CARD)

    local topY = -18
    if opts.emblemFrame or opts.emblemMark then
        local seatBox = CreateFrame("Frame", nil, card)
        seatBox:SetSize(50, 50)
        seatBox:SetPoint("TOP", card, "TOP", 0, topY)
        local seatTex = seatBox:CreateTexture(nil, "ARTWORK", nil, -1)
        seatTex:SetAllPoints(true)
        if seatTex.SetTexture then seatTex:SetTexture(SEAT_TEXTURE) end
        DisablePixelSnap(seatTex)

        local emblemBox = CreateFrame("Frame", nil, seatBox)
        emblemBox:SetSize(38, 38)
        emblemBox:SetPoint("CENTER", seatBox, "CENTER", 0, 0)
        if opts.emblemFrame then
            local ft = emblemBox:CreateTexture(nil, "ARTWORK", nil, 0)
            ft:SetAllPoints(true)
            ft:SetTexture(opts.emblemFrame)
            DisablePixelSnap(ft)
        end
        if opts.emblemMark then
            local mt = emblemBox:CreateTexture(nil, "ARTWORK", nil, 1)
            mt:SetAllPoints(true)
            mt:SetTexture(opts.emblemMark)
            DisablePixelSnap(mt)
            P:TrackColor(function(r, g, b)
                local lr, lg, lb = UI.ComputeLightColor(r, g, b)
                mt:SetVertexColor(lr, lg, lb, 1)
            end)
        end
        topY = topY - 56
    elseif opts.logo then
        local seatBox = CreateFrame("Frame", nil, card)
        seatBox:SetSize(48, 48)
        seatBox:SetPoint("TOP", card, "TOP", 0, topY)
        local seatTex = seatBox:CreateTexture(nil, "ARTWORK", nil, -1)
        seatTex:SetAllPoints(true)
        if seatTex.SetTexture then seatTex:SetTexture(SEAT_TEXTURE) end
        DisablePixelSnap(seatTex)

        local logoTex = seatBox:CreateTexture(nil, "ARTWORK", nil, 1)
        logoTex:SetSize(30, 30)
        logoTex:SetPoint("CENTER", seatBox, "CENTER", 0, 0)
        logoTex:SetTexture(opts.logo)
        DisablePixelSnap(logoTex)
        P:TrackColor(function(r, g, b)
            local lr, lg, lb = UI.ComputeLightColor(r, g, b)
            logoTex:SetVertexColor(lr, lg, lb, 1)
        end)
        topY = topY - 54
    end

    local title = card:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOP", card, "TOP", 0, topY)
    P:Reface(title, 18, "")
    title:SetText(opts.title or opts.name or "")
    title:SetTextColor(1, 1, 1, 1)

    local desc = card:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    desc:SetPoint("TOP", title, "BOTTOM", 0, -10)
    desc:SetWidth(410)
    desc:SetJustifyH("CENTER")
    P:Reface(desc, 11, "")
    desc:SetTextColor(PALETTE.TEXT_SECONDARY[1], PALETTE.TEXT_SECONDARY[2], PALETTE.TEXT_SECONDARY[3], 1)
    desc:SetText(opts.stubDescription or opts.description or "")

    local openLabel = opts.openButtonText or "Open Configuration"
    local openBtn = P:FlatButton(card, {
        text     = openLabel,
        width    = 200,
        height   = 30,
        variant  = "primary",
        fontSize = 12,
        onClick  = function()
            local hidePanel = rawget(_G, "HideUIPanel")
            local settingsPanel = rawget(_G, "SettingsPanel")
            if hidePanel and settingsPanel and settingsPanel.IsShown and settingsPanel:IsShown() then
                hidePanel(settingsPanel)
            end
            P:Open(true)
        end,
    })
    openBtn:SetPoint("TOP", desc, "BOTTOM", 0, -16)
    stub.openButton = openBtn

    local cmds = opts.slashCommands
    if type(cmds) == "table" and #cmds > 0 then
        local div = card:CreateTexture(nil, "ARTWORK")
        div:SetHeight(1)
        div:SetPoint("TOPLEFT", card, "TOPLEFT", 20, -184)
        div:SetPoint("TOPRIGHT", card, "TOPRIGHT", -20, -184)
        div:SetColorTexture(PALETTE.BORDER_NEUTRAL[1], PALETTE.BORDER_NEUTRAL[2],
            PALETTE.BORDER_NEUTRAL[3], PALETTE.BORDER_NEUTRAL[4])

        for i, entry in ipairs(cmds) do
            local col = (i - 1) % 2
            local row = math_floor((i - 1) / 2)
            local x = col == 0 and 22 or 238
            local y = -196 - row * 20

            local cmdFS = card:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            cmdFS:SetPoint("TOPLEFT", card, "TOPLEFT", x, y)
            P:Reface(cmdFS, 11, "")
            cmdFS:SetText(entry[1] or "")
            P:TrackColor(function(r, g, b)
                local t = UI.ComputeAccentTiers(r, g, b)
                cmdFS:SetTextColor(t.accentText[1], t.accentText[2], t.accentText[3], 1)
            end)

            local hintFS = card:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
            hintFS:SetPoint("LEFT", cmdFS, "RIGHT", 6, 0)
            P:Reface(hintFS, 11, "")
            hintFS:SetTextColor(PALETTE.TEXT_MUTED[1], PALETTE.TEXT_MUTED[2], PALETTE.TEXT_MUTED[3], 1)
            hintFS:SetText(entry[2] or "")
        end
    end

    stub:SetScript("OnShow", function() P:RefreshTheme() end)
    P.settingsStub = stub
    return stub
end

function PanelMixin:Register()
    if self.floating then
        local stub = self.settingsStub or BuildSettingsStub(self)
        self.categoryID = UI.RegisterCanvas(stub)
        return self.categoryID
    end
    self.categoryID = UI.RegisterCanvas(self.root)
    return self.categoryID
end

function PanelMixin:Open(forceShow)
    if self.floating then
        if forceShow then
            self.root:Show()
        else
            self.root:SetShown(not self.root:IsShown())
        end
        return
    end
    UI.OpenCategory(self.categoryID)
end
