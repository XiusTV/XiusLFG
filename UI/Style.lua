--[[
    Xius LFG — Shared visual style, fonts, chrome, buttons, scrollbars, and badges.
]]

local addonName, ns = ...

ns.Style = ns.Style or {}
local Style = ns.Style
local Fn = ns.Fn

local type = type
local pairs = pairs
local ipairs = ipairs
local pcall = pcall
local unpack = unpack
local floor = math.floor
local ceil = math.ceil
local max = math.max
local min = math.min
local abs = math.abs
local lower = string.lower

local MODERN_WINDOW_BORDER = { 0.29, 0.29, 0.31, 0.95 } -- XiusCore #4A4A50 neutral metallic
local outerMeta = setmetatable({}, { __mode = "k" })

Style.COLORS = {
    window = { 0.070, 0.060, 0.060, 0.88 },       -- XiusCore Lib.CHARCOAL translucent dark
    windowAlt = { 0.090, 0.080, 0.076, 0.88 },
    sidebarBg = { 0.055, 0.050, 0.048, 0.86 },    -- Subtle left-sidebar separation
    headerTop = { 0.130, 0.112, 0.095, 0.94 },
    headerBottom = { 0.095, 0.082, 0.072, 0.94 },
    headerRule = { 0.549, 0.435, 0.247, 0.80 },   -- Warm gold/bronze divider
    footerRule = { 0.290, 0.290, 0.310, 0.72 },   -- XiusCore #4A4A50 hairline
    footerBg = { 0.065, 0.058, 0.055, 0.90 },
    subFilterBg = { 0.055, 0.050, 0.048, 0.84 },
    subFilterRule = { 0.290, 0.290, 0.310, 0.70 },-- #4A4A50 hairline
    paneHeaderTint = { 0.62, 0.54, 0.44, 1 },
    paneBg = { 0.048, 0.045, 0.044, 0.82 },       -- Recessed translucent inset
    paneBorder = { 0.290, 0.290, 0.310, 0.78 },   -- XiusCore #4A4A50 modern edge
    panelBorder = { 0.651, 0.525, 0.322, 0.96 },  -- #A68652 gold/bronze outer bevel
    panelBorderTexture = "Interface\\Tooltips\\UI-Tooltip-Border",
    noteCardBg = { 0.085, 0.075, 0.068, 0.94 },
    rowEven = { 0.075, 0.068, 0.062, 0.86 },      -- Crisp high-contrast zebra A
    rowOdd = { 0.105, 0.094, 0.082, 0.86 },       -- Crisp high-contrast zebra B
    rowTint = { 0.94, 0.87, 0.75 },
    rowRule = { 0.290, 0.290, 0.310, 0.32 },
    whisperRule = { 0.91, 0.77, 0.50, 0.26 },
    rowHover = { 0.85, 0.66, 0.28, 0.20 },
    whisperHover = { 1, 0.79, 0.51, 0.09 },
    rowSelected = { 0.18, 0.34, 0.58, 0.42 },
    rowMarker = { 1, 209 / 255, 0, 1 },           -- #FFD100 gold marker
    whisperSelectedBorder = { 0.85, 0.65, 0.36, 0.96 },
    filterBorderIdle = { 0.290, 0.290, 0.310, 0.88 },
    filterFillIdle = { 0.060, 0.060, 0.080, 0.88 },
    filterBorderGold = { 1, 209 / 255, 0, 1 },
    filterFillGold = { 0.26, 0.19, 0.09, 0.94 },
    filterBorderGreen = { 0.30, 0.90, 0.42, 1 },
    filterFillGreen = { 0.09, 0.25, 0.11, 0.94 },
    filterBorderRed = { 0.89, 0.30, 0.23, 1 },
    filterFillRed = { 0.38, 0.11, 0.09, 0.94 },
    textLevel = { 0.941, 0.902, 0.824 },          -- #F0E6D2
    textActivity = { 0.847, 0.800, 0.659 },       -- #D8CCA8
    textNote = { 0.98, 0.86, 0.48 },
    textMuted = { 0.76, 0.72, 0.66 },
    inputBorder = { 0.290, 0.290, 0.310, 0.90 },  -- XiusCore #4A4A50 input border
    inputBg = { 0.060, 0.060, 0.080, 0.88 },      -- XiusCore recessed dark input
    blizzRedBg = { 0.431, 0.137, 0.125, 1 },
    blizzRedHover = { 0.529, 0.169, 0.153, 1 },
    blizzRedPress = { 0.306, 0.094, 0.086, 1 },
    blizzRedBorder = { 0.541, 0.427, 0.231, 1 },
    blizzRedBorderHover = { 0.788, 0.643, 0.298, 1 },
    secBtnBg = { 0.169, 0.145, 0.122, 1 },
    secBtnHover = { 0.227, 0.196, 0.161, 1 },
    secBtnPress = { 0.118, 0.102, 0.086, 1 },
    secBtnBorder = { 0.290, 0.290, 0.310, 0.92 },
    secBtnBorderHover = { 0.651, 0.545, 0.294, 1 },
    secBtnText = { 0.902, 0.847, 0.710 },
    btnDisabledBg = { 0.165, 0.141, 0.118, 1 },
    btnDisabledBorder = { 0.290, 0.251, 0.208, 1 },
    btnDisabledText = { 0.478, 0.439, 0.396 },
    bubbleIncoming = { 0.24, 0.22, 0.20 },
    bubbleOutgoing = { 0.06, 0.35, 0.76 },
    chatDivider = { 0.93, 0.74, 0.40, 0.48 },
    goldButtonText = { 1, 0.84, 0.25 },
    scrollTrack = { 0.040, 0.040, 0.050, 0.72 },
    scrollThumb = { 0.83, 0.66, 0.35, 0.92 },
}

local C = Style.COLORS

local ROLE_ICONS = {
    TANK = "tank",
    HEALER = "heal",
    DAMAGER = "dps",
}
local ROLE_TEX_FALLBACK = "Interface\\LFGFrame\\UI-LFG-ICON-ROLES"
local CLASS_TEX_FALLBACK = "Interface\\Glues\\CharacterCreate\\UI-CharacterCreate-Classes"

local atlasCache = {}
local fontsCreated = false

---------------------------------------------------------------------------
-- Fonts
---------------------------------------------------------------------------

local function MakeFont(name, source, height, r, g, b)
    if _G[name] then
        return _G[name]
    end
    local font = CreateFont(name)
    if source then
        font:CopyFontObject(source)
    end
    if height then
        font:SetFontHeight(height)
    end
    if r and g and b then
        font:SetTextColor(r, g, b)
    end
    return font
end

function Style.EnsureFonts()
    if fontsCreated then
        return
    end
    fontsCreated = true
    MakeFont("XiusLFGTextFont", _G.GameFontHighlight, 14)
    MakeFont("XiusLFGHeadingFont", _G.GameFontNormal, 14)
    MakeFont("XiusLFGListingHeadingFont", _G.GameFontNormal, 14, 0.95, 0.77, 0.44)
    MakeFont("XiusLFGListingRowFont", _G.GameFontHighlight, 16)
    MakeFont("XiusLFGListingActivityFont", _G.GameFontHighlight, 12)
    MakeFont("XiusLFGActivityTitleFont", _G.GameFontHighlightLarge, 22, 1, 0.89, 0.66)
    MakeFont("XiusLFGBurgundyButtonFont", _G.GameFontNormalSmall, nil, 0.95, 0.81, 0.51)
    MakeFont("XiusLFGWhisperButtonFont", _G.GameFontNormal, 14, 0.95, 0.81, 0.51)
end

---------------------------------------------------------------------------
-- Utility helpers
---------------------------------------------------------------------------

function Style.HasAtlas(name)
    if not name then
        return false
    end
    if atlasCache[name] ~= nil then
        return atlasCache[name]
    end
    local ok = false
    if _G.C_Texture and type(_G.C_Texture.GetAtlasInfo) == "function" then
        local callOk, info = pcall(_G.C_Texture.GetAtlasInfo, name)
        ok = callOk and info ~= nil and info ~= false
    end
    atlasCache[name] = ok
    return ok
end

function Style.Smooth(tex)
    if not tex then
        return
    end
    if type(tex.SetSnapToPixelGrid) == "function" then
        tex:SetSnapToPixelGrid(false)
    end
    if type(tex.SetTexelSnappingBias) == "function" then
        tex:SetTexelSnappingBias(0)
    end
end

function Style.SetGradient(tex, orientation, r1, g1, b1, a1, r2, g2, b2, a2)
    if not tex then
        return
    end
    if type(_G.CreateColor) == "function" and type(tex.SetGradient) == "function" then
        tex:SetColorTexture(1, 1, 1, 1)
        tex:SetGradient(orientation, _G.CreateColor(r1, g1, b1, a1), _G.CreateColor(r2, g2, b2, a2))
    else
        tex:SetColorTexture((r1 + r2) * 0.5, (g1 + g2) * 0.5, (b1 + b2) * 0.5, (a1 + a2) * 0.5)
    end
end

function Style.PixelSize(desired, frame, minPx)
    if _G.PixelUtil and type(_G.PixelUtil.GetNearestPixelSize) == "function" and frame then
        local scale = frame.GetEffectiveScale and frame:GetEffectiveScale() or 1
        return _G.PixelUtil.GetNearestPixelSize(desired or 1, scale, minPx or 1)
    end
    return max(minPx or 1, desired or 1)
end

function Style.Label(parent, text, fontName)
    Style.EnsureFonts()
    local fs = parent:CreateFontString(nil, "ARTWORK", fontName or "XiusLFGTextFont")
    if text ~= nil then
        fs:SetText(text)
    end
    return fs
end

function Style.HighlightTextOnHover(button, label, baseColor)
    if not button or not label then
        return
    end
    local normal = baseColor or _G.NORMAL_FONT_COLOR
    button:HookScript("OnEnter", function()
        if _G.HIGHLIGHT_FONT_COLOR then
            label:SetTextColor(_G.HIGHLIGHT_FONT_COLOR:GetRGB())
        else
            label:SetTextColor(1, 1, 1)
        end
    end)
    button:HookScript("OnLeave", function()
        if normal and type(normal.GetRGB) == "function" then
            label:SetTextColor(normal:GetRGB())
        elseif type(normal) == "table" and normal[1] then
            label:SetTextColor(normal[1], normal[2], normal[3])
        else
            label:SetTextColor(1, 0.82, 0)
        end
    end)
end

function Style.ClassColorRGB(classFile)
    classFile = type(classFile) == "string" and classFile or nil
    if classFile and _G.RAID_CLASS_COLORS and _G.RAID_CLASS_COLORS[classFile] then
        local c = _G.RAID_CLASS_COLORS[classFile]
        return c.r or 1, c.g or 1, c.b or 1
    end
    return 1, 1, 1
end

function Style.SetClassIcon(tex, classFile)
    if not tex then
        return false
    end
    local key = type(classFile) == "string" and classFile:match("^[A-Z]+$") and classFile or nil
    local atlas = key and ("groupfinder-icon-class-" .. lower(key))
    if atlas and Style.HasAtlas(atlas) then
        tex:SetAtlas(atlas, false, "TRILINEAR")
        tex:SetTexCoord(0, 1, 0, 1)
        Style.Smooth(tex)
        tex:SetDesaturated(false)
        tex:SetVertexColor(1, 1, 1, 1)
        tex:Show()
        return true
    end
    local coords = key and _G.CLASS_ICON_TCOORDS and _G.CLASS_ICON_TCOORDS[key]
    if coords then
        tex:SetTexture(CLASS_TEX_FALLBACK, "CLAMP", "CLAMP", "TRILINEAR")
        tex:SetTexCoord(coords[1], coords[2], coords[3], coords[4])
        Style.Smooth(tex)
        tex:SetDesaturated(false)
        tex:SetVertexColor(1, 1, 1, 1)
        tex:Show()
        return true
    end
    tex:Hide()
    return false
end

function Style.SetRoleGlyph(tex, roleKey, isLarge)
    if not tex then
        return false
    end
    local suffix = ROLE_ICONS[roleKey]
    local atlas = suffix and ("groupfinder-icon-role-" .. (isLarge and "large" or "micro") .. "-" .. suffix)
    if atlas and Style.HasAtlas(atlas) then
        tex:SetAtlas(atlas, false, "TRILINEAR")
        tex:SetTexCoord(0, 1, 0, 1)
        Style.Smooth(tex)
        return true
    end
    if type(_G.GetTexCoordsForRole) == "function" and roleKey then
        local ok, l, r, t, b = pcall(_G.GetTexCoordsForRole, roleKey)
        if ok and l then
            tex:SetTexture(ROLE_TEX_FALLBACK, "CLAMP", "CLAMP", "TRILINEAR")
            tex:SetTexCoord(l, r, t, b)
            Style.Smooth(tex)
            return true
        end
    end
    tex:SetTexture(ROLE_TEX_FALLBACK)
    tex:SetTexCoord(0, 1, 0, 1)
    Style.Smooth(tex)
    return false
end

---------------------------------------------------------------------------
-- Component factories
---------------------------------------------------------------------------

Style.PROXIMITY_COLORS = {
    near = { 0.30, 0.90, 0.40 },
    nearby = { 1.0, 0.78, 0.18 },
    far = { 1.0, 0.48, 0.12 },
    otherContinent = { 1.0, 0.30, 0.25 },
    unknown = { 0.56, 0.56, 0.56 },
}

local filterScaleButtons = {}
local filterScaleFrame

function Style.CreateSidePanel(parent, name)
    local frame = CreateFrame("Frame", name, parent, "BackdropTemplate")
    Fn.GuardBackdrop(frame)
    frame:SetClampedToScreen(true)
    frame:EnableMouse(true)

    local bg = frame:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(unpack(C.window))
    frame._bg = bg

    frame:SetBackdrop({
        edgeFile = C.panelBorderTexture,
        edgeSize = 12,
    })
    frame:SetBackdropBorderColor(unpack(C.panelBorder))
    return frame
end

local function ApplyFlatMatteState(btn, label, palette, hovered, pressed)
    if not btn then
        return
    end
    local enabled = btn.IsEnabled == nil or btn:IsEnabled()
    local bg, border, txt
    if not enabled then
        bg, border, txt = C.btnDisabledBg, C.btnDisabledBorder, C.btnDisabledText
    elseif pressed then
        bg, border, txt = palette.press, palette.borderHover, palette.text
    elseif hovered then
        bg, border, txt = palette.hover, palette.borderHover, palette.textHover or palette.text
    else
        bg, border, txt = palette.bg, palette.border, palette.text
    end
    if btn.SetBackdropColor then
        btn:SetBackdropColor(bg[1], bg[2], bg[3], bg[4] or 1)
        btn:SetBackdropBorderColor(border[1], border[2], border[3], border[4] or 1)
    elseif btn._paper then
        btn._paper:SetColorTexture(bg[1], bg[2], bg[3], bg[4] or 1)
    end
    if label and txt then
        label:SetTextColor(txt[1], txt[2], txt[3])
        label:SetAlpha(1)
        if not btn._noPressOffset then
            label:ClearAllPoints()
            local yOff = (enabled and pressed) and -1 or 0
            label:SetPoint("TOPLEFT", btn, "TOPLEFT", 4, yOff)
            label:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", -4, yOff)
        end
    end
end

local PRIMARY_MATTE = {
    bg = C.blizzRedBg,
    hover = C.blizzRedHover,
    press = C.blizzRedPress,
    border = C.blizzRedBorder,
    borderHover = C.blizzRedBorderHover,
    text = { 0.941, 0.902, 0.824 },
    textHover = { 1, 209 / 255, 0 },
}

local SECONDARY_MATTE = {
    bg = C.secBtnBg,
    hover = C.secBtnHover,
    press = C.secBtnPress,
    border = C.secBtnBorder,
    borderHover = C.secBtnBorderHover,
    text = C.secBtnText,
    textHover = { 1, 0.95, 0.80 },
}

local function BuildFlatMatteButton(parent, text, fontName, palette, width, height)
    Style.EnsureFonts()
    local button = CreateFrame("Button", nil, parent, _G.BackdropTemplateMixin and "BackdropTemplate" or nil)
    if width and height then
        button:SetSize(width, height)
    end
    if button.SetBackdrop then
        Fn.GuardBackdrop(button)
        button:SetBackdrop({
            bgFile = "Interface\\Buttons\\WHITE8X8",
            edgeFile = "Interface\\Buttons\\WHITE8X8",
            tile = false,
            edgeSize = 1,
            insets = { left = 1, right = 1, top = 1, bottom = 1 },
        })
    end

    local paper = button:CreateTexture(nil, "BACKGROUND")
    paper:SetAllPoints()
    paper:SetColorTexture(0, 0, 0, 0)
    button._paper = paper

    local label = Style.Label(button, text or "", fontName or "GameFontNormalSmall")
    label:SetPoint("TOPLEFT", button, "TOPLEFT", 4, 0)
    label:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -4, 0)
    label:SetJustifyH("CENTER")
    label:SetJustifyV("MIDDLE")
    label:SetWordWrap(false)
    label:SetMaxLines(1)
    button.label = label

    local isHovered, isPressed = false, false
    local function Sync()
        ApplyFlatMatteState(button, label, palette, isHovered, isPressed)
    end
    button:SetScript("OnEnter", function()
        isHovered = true
        Sync()
    end)
    button:SetScript("OnLeave", function()
        isHovered, isPressed = false, false
        Sync()
    end)
    button:SetScript("OnMouseDown", function()
        if button:IsEnabled() then
            isPressed = true
            Sync()
        end
    end)
    button:SetScript("OnMouseUp", function()
        isPressed = false
        Sync()
    end)
    button:HookScript("OnEnable", Sync)
    button:HookScript("OnDisable", function()
        isHovered, isPressed = false, false
        Sync()
    end)
    button:HookScript("OnHide", function()
        isHovered, isPressed = false, false
        Sync()
    end)

    Sync()
    return button, label, paper
end

local function HideTemplateRegion(region)
    if not region or Fn.Hidden(region) then
        return
    end
    if type(region.SetAlpha) == "function" then
        pcall(region.SetAlpha, region, 0)
    end
    if type(region.EnableMouse) == "function" and not Fn.InCombatLocked() then
        pcall(region.EnableMouse, region, false)
    end
    if type(region.Hide) == "function" and not Fn.InCombatLocked() then
        pcall(region.Hide, region)
    end
end

-- Exact mirror of XiusCore XiusUISettingsLib CreateWindow / ApplyWindowTheme:
-- Blizzard Modern uses SettingsFrameTemplate's crisp metallic NineSlice border
-- over a dark translucent vertical gradient; Blizzard Classic swaps to
-- UI-DialogBox-Gold-Border over UI-DialogBox-Background.
function Style.CreateXiusOuterFrame(parent, name)
    local frame
    local native = false
    local ok = pcall(function()
        frame = CreateFrame("Frame", name, parent, "SettingsFrameTemplate")
    end)
    if ok and frame and frame.NineSlice then
        native = true
    else
        if frame and frame.Hide then
            pcall(frame.Hide, frame)
        end
        frame = CreateFrame("Frame", name, parent, _G.BackdropTemplateMixin and "BackdropTemplate" or nil)
        Fn.GuardBackdrop(frame)
        if frame.SetBackdrop then
            frame:SetBackdrop({
                bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background",
                edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
                tile = true,
                tileSize = 32,
                edgeSize = 16,
                insets = { left = 4, right = 4, top = 4, bottom = 4 },
            })
            frame:SetBackdropColor(0.06, 0.06, 0.08, 0.94)
            frame:SetBackdropBorderColor(unpack(MODERN_WINDOW_BORDER))
        end
    end

    if native then
        local hideKeys = {
            "TitleText", "TitleContainer", "TitleBg", "TopTileStreaks",
            "CloseButton", "CloseButtonNineSlice", "PortraitContainer", "portrait",
        }
        for i = 1, #hideKeys do
            HideTemplateRegion(frame[hideKeys[i]])
        end
        if frame.Bg and frame.Bg.SetAlpha then
            pcall(frame.Bg.SetAlpha, frame.Bg, 0)
        end
        if frame.Background and frame.Background.SetAlpha then
            pcall(frame.Background.SetAlpha, frame.Background, 0)
        end
    end

    local windowBg
    local bgOk = pcall(function()
        windowBg = frame:CreateTexture(nil, "BACKGROUND", nil, -8)
    end)
    if not bgOk or not windowBg then
        windowBg = frame:CreateTexture(nil, "BACKGROUND")
    end
    windowBg:SetPoint("TOPLEFT", frame, "TOPLEFT", 4, -4)
    windowBg:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -4, 4)

    outerMeta[frame] = {
        nativeChrome = native,
        windowBg = windowBg,
        classicBorder = nil,
    }
    Style.ApplyXiusOuterTheme(frame, false)
    return frame
end

function Style.ApplyXiusOuterTheme(frame, classic)
    if not frame then
        return
    end
    local meta = outerMeta[frame]
    local bg = meta and meta.windowBg
    if bg then
        if classic then
            bg:SetTexture("Interface\\DialogFrame\\UI-DialogBox-Background")
            bg:SetVertexColor(0.95, 0.92, 0.88, 0.96)
        elseif type(bg.SetGradient) == "function" and type(_G.CreateColor) == "function" then
            bg:SetTexture("Interface\\Buttons\\WHITE8X8")
            bg:SetVertexColor(1, 1, 1, 1)
            local gOk = pcall(bg.SetGradient, bg, "VERTICAL",
                _G.CreateColor(0.05, 0.04, 0.04, 0.95),
                _G.CreateColor(0.09, 0.08, 0.07, 0.92))
            if not gOk then
                bg:SetColorTexture(0.07, 0.06, 0.06, 0.92)
            end
        else
            bg:SetColorTexture(0.07, 0.06, 0.06, 0.92)
        end
    end

    if classic then
        if meta and meta.nativeChrome and frame.NineSlice and frame.NineSlice.Hide then
            pcall(frame.NineSlice.Hide, frame.NineSlice)
        end
        if meta and not meta.classicBorder and _G.BackdropTemplateMixin then
            local cb = CreateFrame("Frame", nil, frame, "BackdropTemplate")
            cb:SetAllPoints(frame)
            cb:SetFrameLevel((Fn.Num(frame:GetFrameLevel()) or 1) + 1)
            cb:EnableMouse(false)
            Fn.GuardBackdrop(cb)
            if cb.SetBackdrop then
                cb:SetBackdrop({
                    bgFile = nil,
                    edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Gold-Border",
                    tile = true,
                    tileSize = 32,
                    edgeSize = 32,
                    insets = { left = 8, right = 8, top = 8, bottom = 8 },
                })
                cb:SetBackdropBorderColor(1, 1, 1, 1)
            end
            meta.classicBorder = cb
        end
        if meta and meta.classicBorder then
            meta.classicBorder:Show()
        elseif frame.SetBackdrop then
            Fn.GuardBackdrop(frame)
            frame:SetBackdrop({
                bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background-Dark",
                edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Gold-Border",
                tile = true,
                tileSize = 32,
                edgeSize = 32,
                insets = { left = 8, right = 8, top = 8, bottom = 8 },
            })
            frame:SetBackdropColor(0, 0, 0, 0.90)
            frame:SetBackdropBorderColor(1, 1, 1, 1)
        end
    else
        if meta and meta.classicBorder then
            meta.classicBorder:Hide()
        end
        if meta and meta.nativeChrome and frame.NineSlice and frame.NineSlice.Show then
            pcall(frame.NineSlice.Show, frame.NineSlice)
        elseif frame.SetBackdrop then
            Fn.GuardBackdrop(frame)
            frame:SetBackdrop({
                bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background",
                edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
                tile = true,
                tileSize = 32,
                edgeSize = 16,
                insets = { left = 4, right = 4, top = 4, bottom = 4 },
            })
            frame:SetBackdropColor(0.06, 0.06, 0.08, 0.94)
            frame:SetBackdropBorderColor(unpack(MODERN_WINDOW_BORDER))
        end
    end
end

function Style.GetOuterFrameMeta(frame)
    return frame and outerMeta[frame] or nil
end

function Style.FitButtonWidth(btn, minWidth, pad)
    if not btn then
        return minWidth or 0
    end
    local fs = (type(btn.GetFontString) == "function" and btn:GetFontString()) or btn.label or btn.Text
    local textW = 0
    if fs then
        if type(fs.GetStringWidth) == "function" then
            textW = Fn.Num(fs:GetStringWidth()) or 0
        elseif type(fs.GetUnboundedStringWidth) == "function" then
            textW = Fn.Num(fs:GetUnboundedStringWidth()) or 0
        end
    end
    local target = max(minWidth or 0, ceil(textW + (pad or 20)))
    if target > 0 and type(btn.SetWidth) == "function" then
        btn:SetWidth(target)
    end
    return target
end

function Style.SetButtonText(btn, text, minWidth, pad)
    if not btn then
        return 0
    end
    local str = text or ""
    if type(btn.SetText) == "function" then
        btn:SetText(str)
    elseif btn.label and type(btn.label.SetText) == "function" then
        btn.label:SetText(str)
    end
    if btn.label and type(btn.GetFontString) == "function" then
        local fs = btn:GetFontString()
        if fs and fs ~= btn.label and type(btn.label.SetText) == "function" then
            btn.label:SetText(str)
        end
    end
    return Style.FitButtonWidth(btn, minWidth, pad or 22)
end

local function CreateNativeXiusButton(parent, text, width, height, fontName)
    Style.EnsureFonts()
    local btn
    local ok = pcall(function()
        btn = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    end)
    if not ok or not btn or type(btn.GetFontString) ~= "function" then
        return nil
    end
    local h = height and max(22, height) or 22
    if width or height then
        btn:SetSize(width or 80, h)
    end
    btn:SetText(text or "")
    local lbl = btn:GetFontString() or btn.Text
    if not lbl then
        lbl = Style.Label(btn, text or "", fontName or "GameFontNormalSmall")
        lbl:SetPoint("CENTER", 0, 0)
    end
    btn.label = lbl
    if text and text ~= "" and width then
        Style.FitButtonWidth(btn, width, 22)
    end
    local paper = btn:CreateTexture(nil, "BACKGROUND")
    paper:SetAllPoints()
    paper:SetColorTexture(0, 0, 0, 0)
    btn._paper = paper
    return btn, lbl, paper
end

function Style.CreatePanelButton(parent, text, _, fontName)
    return BuildFlatMatteButton(parent, text, fontName or "GameFontNormalSmall", SECONDARY_MATTE)
end

function Style.CreateDarkButton(parent, text, fontName)
    return BuildFlatMatteButton(parent, text, fontName or "XiusLFGHeadingFont", SECONDARY_MATTE)
end

function Style.CreateWarmButton(parent, text, fontName)
    local nb, nlbl, npaper = CreateNativeXiusButton(parent, text, nil, nil, fontName)
    if nb then return nb, nlbl, npaper end
    return BuildFlatMatteButton(parent, text, fontName or "XiusLFGHeadingFont", SECONDARY_MATTE)
end

function Style.CreateBurgundyButton(parent, text, fontName)
    local nb, nlbl, npaper = CreateNativeXiusButton(parent, text, nil, nil, fontName)
    if nb then return nb, nlbl, npaper end
    return BuildFlatMatteButton(parent, text, fontName or "XiusLFGBurgundyButtonFont", PRIMARY_MATTE)
end

function Style.CreateBlizzardButton(parent, text, width, height)
    local nb, nlbl, npaper = CreateNativeXiusButton(parent, text, width or 86, height or 24, "GameFontNormalSmall")
    if nb then return nb, nlbl, npaper end
    return BuildFlatMatteButton(parent, text, "GameFontNormalSmall", PRIMARY_MATTE, width or 86, height or 24)
end

function Style.CreateSecondaryButton(parent, text, width, height)
    local nb, nlbl, npaper = CreateNativeXiusButton(parent, text, width or 86, height or 24, "GameFontNormalSmall")
    if nb then return nb, nlbl, npaper end
    return BuildFlatMatteButton(parent, text, "GameFontNormalSmall", SECONDARY_MATTE, width or 86, height or 24)
end

-- Exact mirror of XiusCore XiusUISettingsLib CreateSubTabButton (UIPanelButtonTemplate + 1px gold edges + 2px bottom mark)
function Style.CreateXiusSubTab(parent, text, width, height)
    local btn, lbl = CreateNativeXiusButton(parent, text, width or 72, height or 22, "GameFontNormalSmall")
    if not btn then
        btn, lbl = BuildFlatMatteButton(parent, text, "GameFontNormalSmall", SECONDARY_MATTE, width or 72, height or 22)
    end
    local function MakeEdge(w, h)
        local tex = btn:CreateTexture(nil, "OVERLAY")
        if w then tex:SetWidth(w) end
        if h then tex:SetHeight(h) end
        tex:SetColorTexture(1, 209 / 255, 0, 0.92)
        tex:Hide()
        return tex
    end
    local topE = MakeEdge(nil, 1)
    topE:SetPoint("TOPLEFT", btn, "TOPLEFT", 1, -1)
    topE:SetPoint("TOPRIGHT", btn, "TOPRIGHT", -1, -1)
    local leftE = MakeEdge(1, nil)
    leftE:SetPoint("TOPLEFT", btn, "TOPLEFT", 1, -1)
    leftE:SetPoint("BOTTOMLEFT", btn, "BOTTOMLEFT", 1, 1)
    local rightE = MakeEdge(1, nil)
    rightE:SetPoint("TOPRIGHT", btn, "TOPRIGHT", -1, -1)
    rightE:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", -1, 1)
    local mark = MakeEdge(nil, 2)
    mark:SetPoint("BOTTOMLEFT", btn, "BOTTOMLEFT", 2, 1)
    mark:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", -2, 1)
    return btn, lbl, { topE, leftE, rightE, mark }
end

function Style.CreateWhisperButton(parent)
    Style.EnsureFonts()
    local btn, label = Style.CreateBurgundyButton(parent, "Whispers", "XiusLFGWhisperButtonFont")
    label:SetPoint("TOPLEFT", btn, "TOPLEFT", 5, 1.5)
    label:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", -3, 1.5)

    local glow = CreateFrame("Frame", nil, btn, "BackdropTemplate")
    Fn.GuardBackdrop(glow)
    glow:SetPoint("TOPLEFT", btn, "TOPLEFT", -4, 4)
    glow:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", 4, -4)
    glow:SetFrameLevel(max(1, btn:GetFrameLevel() - 1))
    glow:EnableMouse(false)
    glow:SetBackdrop({
        edgeFile = C.panelBorderTexture,
        edgeSize = 12,
    })
    glow:SetBackdropBorderColor(1, 0.70, 0.21, 1)
    glow:Hide()

    local pulse = glow:CreateAnimationGroup()
    pulse:SetLooping("BOUNCE")
    local fade = pulse:CreateAnimation("Alpha")
    fade:SetOrder(1)
    fade:SetFromAlpha(1)
    fade:SetToAlpha(0.15)
    fade:SetDuration(1.8)
    fade:SetSmoothing("IN_OUT")

    local unreadActive = false
    local function SyncGlow(restart)
        if not unreadActive or not btn:IsVisible() then
            pulse:Stop()
            glow:SetAlpha(1)
            glow:Hide()
            return
        end
        glow:Show()
        if restart then
            pulse:Stop()
        end
        if not pulse:IsPlaying() then
            glow:SetAlpha(1)
            pulse:Play()
        end
    end
    btn:HookScript("OnShow", function() SyncGlow(false) end)
    btn:HookScript("OnHide", function()
        pulse:Stop()
        glow:Hide()
    end)

    function btn:SetUnreadGlow(hasUnread, restart)
        unreadActive = hasUnread and true or false
        SyncGlow(restart)
    end

    return btn, label
end

function Style.CreateCloseButton(parent)
    local btn = Style.CreateBurgundyButton(parent, "")
    btn:SetSize(26, 26)
    local cross = CreateFrame("Frame", nil, btn)
    cross:SetSize(12, 12)
    cross:SetPoint("CENTER", btn, "CENTER", 0.5, 0)
    cross:EnableMouse(false)
    for _, pts in ipairs({ { -4, 4, 4, -4 }, { -4, -4, 4, 4 } }) do
        local line = cross:CreateLine(nil, "ARTWORK")
        line:SetThickness(1.8)
        line:SetColorTexture(0.95, 0.81, 0.51, 1)
        line:SetStartPoint("CENTER", cross, pts[1], pts[2])
        line:SetEndPoint("CENTER", cross, pts[3], pts[4])
    end
    return btn
end

function Style.CreateFilterButton(parent, width, height, isClassFilter)
    local btn = CreateFrame("Button", nil, parent)
    btn:SetSize(width, height)

    local hover = btn:CreateTexture(nil, "HIGHLIGHT")
    hover:SetAllPoints()
    hover:SetColorTexture(unpack(C.rowHover))
    hover:SetAlpha(1)

    btn.border = btn:CreateTexture(nil, "BACKGROUND")
    btn.border:SetAllPoints()
    btn.fill = btn:CreateTexture(nil, "BACKGROUND", nil, 1)

    local function UpdateInset()
        local inset = 1
        if _G.PixelUtil and type(_G.PixelUtil.GetPixelToUIUnitFactor) == "function" then
            local scale = btn:GetEffectiveScale()
            if scale and scale > 0 then
                inset = _G.PixelUtil.GetPixelToUIUnitFactor() / scale
            end
        end
        btn.fill:SetPoint("TOPLEFT", inset, -inset)
        btn.fill:SetPoint("BOTTOMRIGHT", -inset, inset)
    end
    if type(btn.border.SetSnapToPixelGrid) == "function" then
        btn.border:SetSnapToPixelGrid(true)
        btn.fill:SetSnapToPixelGrid(true)
    end
    btn:HookScript("OnShow", UpdateInset)
    btn.UpdatePixelInset = UpdateInset
    filterScaleButtons[#filterScaleButtons + 1] = btn
    if not filterScaleFrame then
        filterScaleFrame = CreateFrame("Frame")
        filterScaleFrame:RegisterEvent("UI_SCALE_CHANGED")
        filterScaleFrame:SetScript("OnEvent", function()
            for i = 1, #filterScaleButtons do
                local b = filterScaleButtons[i]
                if b and b.UpdatePixelInset and b:IsVisible() then
                    b.UpdatePixelInset()
                end
            end
        end)
    end
    UpdateInset()

    local slash = btn:CreateLine(nil, "OVERLAY")
    slash:SetThickness(2.2)
    slash:SetStartPoint("TOPLEFT", btn, 4, -4)
    slash:SetEndPoint("BOTTOMRIGHT", btn, -4, 4)
    slash:Hide()
    btn.slash = slash
    btn.isClassFilter = isClassFilter and true or false

    function btn:SetFilterState(state, disabled)
        if disabled then
            self:SetEnabled(false)
            self:SetAlpha(0.42)
            if self.icon and self.icon.SetDesaturated then
                self.icon:SetDesaturated(true)
            end
            self.slash:SetColorTexture(0.54, 0.42, 0.29, 1)
            self.slash:Show()
            self.border:SetColorTexture(unpack(C.filterBorderIdle))
            self.fill:SetColorTexture(unpack(C.filterFillIdle))
            return
        end
        self:SetEnabled(true)
        self:SetAlpha(1)
        if self.icon and self.icon.SetDesaturated then
            self.icon:SetDesaturated(false)
        end
        if state == true then
            self.slash:Hide()
            if self.isClassFilter then
                self.border:SetColorTexture(unpack(C.filterBorderGreen))
                self.fill:SetColorTexture(unpack(C.filterFillGreen))
            else
                self.border:SetColorTexture(unpack(C.filterBorderGold))
                self.fill:SetColorTexture(unpack(C.filterFillGold))
            end
        elseif state == false then
            self.border:SetColorTexture(unpack(C.filterBorderRed))
            self.fill:SetColorTexture(unpack(C.filterFillRed))
            self.slash:SetColorTexture(0.89, 0.30, 0.23, 1)
            self.slash:Show()
        else
            self.slash:Hide()
            self.border:SetColorTexture(unpack(C.filterBorderIdle))
            self.fill:SetColorTexture(unpack(C.filterFillIdle))
        end
    end

    btn:SetFilterState(nil, false)
    return btn
end

function Style.CreateRoleBadge(parent, size)
    local badge = CreateFrame("Frame", nil, parent)
    badge:SetSize(size, size)

    local circle = badge:CreateTexture(nil, "ARTWORK", nil, 1)
    circle:SetPoint("CENTER")
    circle:SetSize(size - 2, size - 2)
    Style.Smooth(circle)

    local glyph = badge:CreateTexture(nil, "ARTWORK", nil, 3)
    glyph:SetPoint("CENTER")
    Style.Smooth(glyph)

    local lastRole, lastClass, lastGroup
    function badge:SetRole(roleKey, classFile, isGroup)
        if not roleKey or not ROLE_ICONS[roleKey] then
            circle:Hide()
            glyph:Hide()
            lastRole = nil
            return false
        end
        local key = type(classFile) == "string" and classFile:match("^[A-Z]+$") and classFile or nil
        if lastRole == roleKey and lastClass == key and lastGroup == isGroup then
            return true
        end
        lastRole, lastClass, lastGroup = roleKey, key, isGroup

        local color = key and _G.RAID_CLASS_COLORS and _G.RAID_CLASS_COLORS[key]
        local glyphSize = color and max(8, size - 6) or size
        glyph:SetSize(glyphSize, glyphSize)

        if color and key then
            local classAtlas = "groupfinder-icon-class-color-" .. lower(key)
            if Style.HasAtlas(classAtlas) then
                circle:SetAtlas(classAtlas, false, "TRILINEAR")
                circle:SetVertexColor(1, 1, 1, 1)
            else
                circle:SetAtlas("CircleMask", false, "TRILINEAR")
                circle:SetVertexColor(color.r or 1, color.g or 1, color.b or 1, 1)
            end
            circle:SetSize(size - 2, size - 2)
            circle:Show()
        else
            circle:Hide()
        end

        Style.SetRoleGlyph(glyph, roleKey, not color and isGroup)
        glyph:SetDesaturated(false)
        glyph:SetVertexColor(1, 1, 1, 1)
        glyph:Show()
        return true
    end

    return badge
end

function Style.CreateJoinRequestIcon(button, size)
    size = size or 16
    local icon = CreateFrame("Frame", nil, button)
    icon:SetSize(size, size)
    icon:SetPoint("CENTER")
    icon:EnableMouse(false)
    local scale = size / 16
    local segments = {
        { 1, 6, 7, 6 },
        { 7, 6, 7, -6 },
        { 7, -6, 1, -6 },
        { -7, 0, 3, 0 },
        { -1, 4, 3, 0 },
        { 3, 0, -1, -4 },
    }
    for _, pts in ipairs(segments) do
        local line = icon:CreateLine(nil, "ARTWORK")
        line:SetThickness(1.7 * scale)
        line:SetColorTexture(1, 0.84, 0.52, 1)
        line:SetStartPoint("CENTER", icon, pts[1] * scale, pts[2] * scale)
        line:SetEndPoint("CENTER", icon, pts[3] * scale, pts[4] * scale)
    end
    return icon
end

function Style.AddContactFeedback(button, icon, scale)
    scale = scale or 1
    local hoverSize = floor(28 * scale + 0.5)
    local pressedSize = floor(24 * scale + 0.5)
    local releasedSize = floor(34 * scale + 0.5)

    local glow = button:CreateTexture(nil, "ARTWORK", nil, -1)
    glow:SetPoint("CENTER")
    if Style.HasAtlas("CircleMask") then
        glow:SetAtlas("CircleMask", false)
    else
        glow:SetColorTexture(1, 0.72, 0.24, 0.35)
    end
    glow:SetBlendMode("ADD")
    glow:SetVertexColor(1, 0.72, 0.24, 0.45)

    local pressed, releaseTimer
    local function RestoreHover()
        if releaseTimer then
            releaseTimer:Cancel()
            releaseTimer = nil
        end
        icon:SetPoint("CENTER", 0, 0)
        glow:SetSize(hoverSize, hoverSize)
        glow:SetAlpha(0.55)
    end
    local function ClearFeedback()
        pressed = false
        RestoreHover()
        glow:Hide()
    end
    ClearFeedback()

    button:HookScript("OnEnter", function(self)
        if self:IsEnabled() then
            glow:Show()
        end
    end)
    button:HookScript("OnLeave", ClearFeedback)
    button:HookScript("OnHide", ClearFeedback)
    button:HookScript("OnDisable", ClearFeedback)
    button:SetScript("OnMouseDown", function(self, mouseBtn)
        if mouseBtn == "LeftButton" and self:IsEnabled() then
            RestoreHover()
            pressed = true
            icon:SetPoint("CENTER", 1, -1)
            glow:SetSize(pressedSize, pressedSize)
            glow:SetAlpha(0.8)
        end
    end)
    button:SetScript("OnMouseUp", function(_, mouseBtn, upInside)
        if mouseBtn ~= "LeftButton" or not pressed then
            return
        end
        pressed = false
        if upInside == false then
            ClearFeedback()
            return
        end
        icon:SetPoint("CENTER", 0, 0)
        glow:SetSize(releasedSize, releasedSize)
        glow:SetAlpha(0.9)
        if _G.C_Timer and type(_G.C_Timer.NewTimer) == "function" then
            releaseTimer = _G.C_Timer.NewTimer(0.16, function()
                releaseTimer = nil
                RestoreHover()
            end)
        else
            RestoreHover()
        end
    end)
end

function Style.CreateSortChevron(parent)
    local frame = CreateFrame("Frame", nil, parent)
    frame:SetSize(12, 12)
    frame:EnableMouse(false)

    local left = frame:CreateLine(nil, "OVERLAY")
    left:SetThickness(1.6)
    left:SetColorTexture(1, 0.82, 0, 1)

    local right = frame:CreateLine(nil, "OVERLAY")
    right:SetThickness(1.6)
    right:SetColorTexture(1, 0.82, 0, 1)

    function frame:SetDescending(desc)
        if desc then
            left:SetStartPoint("CENTER", frame, -3.5, 2)
            left:SetEndPoint("CENTER", frame, 0, -2)
            right:SetStartPoint("CENTER", frame, 0, -2)
            right:SetEndPoint("CENTER", frame, 3.5, 2)
        else
            left:SetStartPoint("CENTER", frame, -3.5, -2)
            left:SetEndPoint("CENTER", frame, 0, 2)
            right:SetStartPoint("CENTER", frame, 0, 2)
            right:SetEndPoint("CENTER", frame, 3.5, -2)
        end
    end

    frame:SetDescending(false)
    frame:Hide()
    return frame
end

function Style.CreateMinimalScroll(parent, opts)
    opts = opts or {}
    local width = opts.width or 9
    local gap = opts.gap or 2
    local wheelStep = opts.wheelStep or 48
    local wheelSpeed = opts.wheelSpeed or 22

    local scroll = CreateFrame("ScrollFrame", nil, parent)
    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(1, 1)
    scroll:SetScrollChild(content)
    scroll:EnableMouseWheel(true)

    local slider = CreateFrame("Slider", nil, parent)
    slider:SetOrientation("VERTICAL")
    slider:SetWidth(width)
    slider:SetPoint("TOPLEFT", scroll, "TOPRIGHT", gap, -1)
    slider:SetPoint("BOTTOMLEFT", scroll, "BOTTOMRIGHT", gap, 1)
    slider:SetMinMaxValues(0, 1)
    slider:SetValue(0)
    slider:EnableMouse(true)

    if opts.leftRule then
        local rule = slider:CreateTexture(nil, "BORDER")
        rule:SetPoint("TOPRIGHT", slider, "TOPLEFT", 0, 1)
        rule:SetPoint("BOTTOMRIGHT", slider, "BOTTOMLEFT", 0, -1)
        rule:SetWidth(1)
        rule:SetColorTexture(unpack(C.panelBorder))
    end

    local track = slider:CreateTexture(nil, "BACKGROUND")
    track:SetAllPoints()
    track:SetColorTexture(unpack(C.scrollTrack))

    local thumb = slider:CreateTexture(nil, "ARTWORK")
    thumb:SetSize(max(5, width - 2), 26)
    thumb:SetColorTexture(unpack(C.scrollThumb))
    slider:SetThumbTexture(thumb)
    slider:Hide()

    local wheelTarget, wheelMax, applyingWheel
    local function StopWheel()
        if wheelTarget ~= nil then
            wheelTarget, wheelMax = nil, nil
            scroll:SetScript("OnUpdate", nil)
        end
    end

    local function AdvanceWheel(_, elapsed)
        local _, maximum = slider:GetMinMaxValues()
        if not scroll:IsVisible() or maximum ~= wheelMax then
            StopWheel()
            return
        end
        local value = slider:GetValue()
        if type(value) ~= "number" or type(wheelTarget) ~= "number" then
            StopWheel()
            return
        end
        local fraction = min(1, elapsed * wheelSpeed)
        local nextVal = value + (wheelTarget - value) * fraction
        if fraction == 1 or abs(wheelTarget - nextVal) < 0.5 then
            nextVal = wheelTarget
            StopWheel()
        end
        if type(nextVal) ~= "number" then
            return
        end
        applyingWheel = true
        slider:SetValue(nextVal)
        applyingWheel = false
    end

    slider:SetScript("OnValueChanged", function(_, value)
        if not applyingWheel then
            StopWheel()
        end
        scroll:SetVerticalScroll(value)
        if opts.onScroll then
            opts.onScroll(value)
        end
    end)

    local function OnWheel(_, delta)
        if not scroll:IsVisible() then
            return
        end
        local _, maximum = slider:GetMinMaxValues()
        if maximum <= 0 then
            StopWheel()
            return
        end
        if wheelTarget and maximum ~= wheelMax then
            StopWheel()
        end
        local value = slider:GetValue()
        local target = max(0, min(maximum, (wheelTarget or value) - delta * wheelStep))
        if target == value then
            StopWheel()
        else
            if wheelTarget == nil then
                scroll:SetScript("OnUpdate", AdvanceWheel)
            end
            wheelTarget, wheelMax = target, maximum
        end
    end

    scroll:SetScript("OnMouseWheel", OnWheel)
    slider:EnableMouseWheel(true)
    slider:SetScript("OnMouseWheel", OnWheel)
    scroll:HookScript("OnHide", StopWheel)
    slider:HookScript("OnMouseDown", StopWheel)

    function scroll:StopWheelScroll()
        StopWheel()
    end

    function scroll:OnWheel(delta)
        OnWheel(scroll, delta)
    end

    function scroll:UpdateRange(contentHeight, resetScroll, scrollToBottom)
        if contentHeight then
            content:SetHeight(max(1, contentHeight))
        end
        scroll:UpdateScrollChildRect()
        local viewH = scroll:GetHeight() or 0
        local childH = content:GetHeight() or 0
        local maxOffset = max(0, childH - viewH)
        local prevVal = slider:GetValue() or 0
        local _, prevMax = slider:GetMinMaxValues()
        if resetScroll or maxOffset ~= prevMax then
            StopWheel()
        end
        slider:SetMinMaxValues(0, maxOffset)
        local targetVal
        if scrollToBottom then
            targetVal = maxOffset
        elseif resetScroll then
            targetVal = 0
        else
            targetVal = min(prevVal, maxOffset)
        end
        slider:SetValue(targetVal)
        scroll:SetVerticalScroll(slider:GetValue())
        slider:SetShown(maxOffset > 0.5 and scroll:IsShown())
        return maxOffset
    end

    return scroll, content, slider
end
