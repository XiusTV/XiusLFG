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
local max = math.max
local min = math.min
local abs = math.abs
local lower = string.lower

Style.COLORS = {
    -- Warm Group Finder base: translucent so stock GF art reads through.
    window = { 0.10, 0.08, 0.06, 0.55 },
    headerTop = { 0.14, 0.11, 0.08, 0.72 },
    headerBottom = { 0.09, 0.07, 0.05, 0.55 },
    headerRule = { 0.55, 0.42, 0.24, 0.70 },
    footerRule = { 0.55, 0.42, 0.24, 0.65 },
    footerBg = { 0.08, 0.06, 0.045, 0.70 },
    subFilterBg = { 0.09, 0.07, 0.05, 0.55 },
    subFilterRule = { 0.48, 0.36, 0.20, 0.55 },
    paneHeaderTint = { 0.72, 0.62, 0.48, 1 },
    paneBg = { 0.06, 0.045, 0.032, 0.38 },
    paneBorder = { 0.72, 0.58, 0.34, 1 },
    panelBorder = { 0.78, 0.64, 0.38, 1 },
    panelBorderTexture = "Interface\\Tooltips\\UI-Tooltip-Border",
    panelBgTexture = "Interface\\DialogFrame\\UI-DialogBox-Background-Dark",
    noteCardBg = { 0.10, 0.08, 0.055, 0.92 },
    rowTint = { 0.94, 0.87, 0.75 },
    rowRule = { 0.91, 0.77, 0.50, 0.10 },
    whisperRule = { 0.91, 0.77, 0.50, 0.26 },
    rowHover = { 1, 0.79, 0.51, 0.23 },
    whisperHover = { 1, 0.79, 0.51, 0.09 },
    rowSelected = { 0.83, 0.57, 0.30, 0.38 },
    rowMarker = { 0.97, 0.73, 0.38, 1 },
    whisperSelectedBorder = { 0.85, 0.65, 0.36, 0.96 },
    filterBorderIdle = { 0.50, 0.40, 0.26, 1 },
    filterFillIdle = { 0.10, 0.08, 0.055, 0.85 },
    filterBorderGold = { 0.95, 0.78, 0.35, 1 },
    filterFillGold = { 0.28, 0.20, 0.08, 0.95 },
    filterBorderGreen = { 0.25, 0.90, 0.35, 1 },
    filterFillGreen = { 0.07, 0.23, 0.09, 1 },
    filterBorderRed = { 0.89, 0.30, 0.23, 1 },
    filterFillRed = { 0.46, 0.13, 0.10, 1 },
    textLevel = { 0.9, 0.84, 0.73 },
    textActivity = { 0.80, 0.76, 0.69 },
    textNote = { 0.94, 0.83, 0.53 },
    textMuted = { 0.76, 0.70, 0.62 },
    inputBorder = { 0.55, 0.42, 0.24, 1 },
    inputBg = { 0.06, 0.045, 0.032, 0.90 },
    bubbleIncoming = { 0.24, 0.22, 0.20 },
    bubbleOutgoing = { 0.06, 0.35, 0.76 },
    chatDivider = { 0.93, 0.74, 0.40, 0.48 },
    goldButtonText = { 0.95, 0.81, 0.51 },
    scrollThumb = { 0.83, 0.66, 0.35, 1 },
}

local C = Style.COLORS

local ROLE_ICONS = {
    TANK = "tank",
    HEALER = "heal",
    DAMAGER = "dps",
}
local ROLE_TEX_FALLBACK = "Interface\\LFGFrame\\UI-LFG-ICON-ROLES"
-- Classic/Forever UI-LFG-ICON-ROLES sheet (256x256, 67x67 cells via GetTexCoordsByGrid).
-- Prefer these over atlases: Forever atlas names have shown wrong glyphs (eyes/checks).
local ROLE_TEX_COORDS = {
    TANK = { 0, 67 / 256, 67 / 256, 134 / 256 },
    HEALER = { 67 / 256, 134 / 256, 0, 67 / 256 },
    DAMAGER = { 67 / 256, 134 / 256, 67 / 256, 134 / 256 },
}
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
    -- Stock sheet coords first — reliable tank/heal/dps on Classic Forever.
    if type(_G.GetTexCoordsForRole) == "function" and roleKey then
        local ok, l, r, t, b = pcall(_G.GetTexCoordsForRole, roleKey)
        if ok and type(l) == "number" and type(r) == "number" then
            tex:SetTexture(ROLE_TEX_FALLBACK, "CLAMP", "CLAMP", "TRILINEAR")
            tex:SetTexCoord(l, r, t, b)
            Style.Smooth(tex)
            tex:SetDesaturated(false)
            tex:SetVertexColor(1, 1, 1, 1)
            return true
        end
    end
    local coords = ROLE_TEX_COORDS[roleKey]
    if coords then
        tex:SetTexture(ROLE_TEX_FALLBACK, "CLAMP", "CLAMP", "TRILINEAR")
        tex:SetTexCoord(coords[1], coords[2], coords[3], coords[4])
        Style.Smooth(tex)
        tex:SetDesaturated(false)
        tex:SetVertexColor(1, 1, 1, 1)
        return true
    end
    -- Atlases only after sheet coords; some Forever builds mis-map role atlases.
    local suffix = ROLE_ICONS[roleKey]
    local atlas = suffix and ("groupfinder-icon-role-" .. (isLarge and "large" or "micro") .. "-" .. suffix)
    if atlas and Style.HasAtlas(atlas) then
        tex:SetAtlas(atlas, false, "TRILINEAR")
        tex:SetTexCoord(0, 1, 0, 1)
        Style.Smooth(tex)
        tex:SetDesaturated(false)
        tex:SetVertexColor(1, 1, 1, 1)
        return true
    end
    tex:Hide()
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

    -- Tooltip-edge chrome matches stock GF inset panes (not flat charcoal alone).
    frame:SetBackdrop({
        bgFile = C.panelBgTexture,
        edgeFile = C.panelBorderTexture,
        edgeSize = 14,
        insets = { left = 3, right = 3, top = 3, bottom = 3 },
    })
    frame:SetBackdropBorderColor(unpack(C.panelBorder))
    frame:SetBackdropColor(0.08, 0.06, 0.04, 0.55)
    return frame
end

function Style.CreatePanelButton(parent, text, bgColor, fontName)
    Style.EnsureFonts()
    local button = CreateFrame("Button", nil, parent, "BackdropTemplate")
    Fn.GuardBackdrop(button)
    button:SetBackdrop({
        bgFile = C.panelBgTexture,
        edgeFile = C.panelBorderTexture,
        edgeSize = 10,
        insets = { left = 2, right = 2, top = 2, bottom = 2 },
    })
    button:SetBackdropBorderColor(unpack(C.panelBorder))
    button:SetBackdropColor(0.10, 0.08, 0.055, 0.85)

    local paper = button:CreateTexture(nil, "BACKGROUND")
    paper:SetPoint("TOPLEFT", 3, -3)
    paper:SetPoint("BOTTOMRIGHT", -3, 3)
    local fill = bgColor or C.window
    paper:SetColorTexture(fill[1], fill[2], fill[3], fill[4] or 0.75)
    button._paper = paper

    local highlight = button:CreateTexture(nil, "HIGHLIGHT")
    highlight:SetPoint("TOPLEFT", 3, -3)
    highlight:SetPoint("BOTTOMRIGHT", -3, 3)
    highlight:SetColorTexture(1, 0.82, 0.42, 0.10)
    button._highlight = highlight

    local pressed = button:CreateTexture(nil, "ARTWORK")
    pressed:SetPoint("TOPLEFT", 3, -3)
    pressed:SetPoint("BOTTOMRIGHT", -3, 3)
    pressed:SetColorTexture(0.025, 0.018, 0.010, 0.18)
    button:SetPushedTexture(pressed)

    local disabled = button:CreateTexture(nil, "ARTWORK")
    disabled:SetPoint("TOPLEFT", 3, -3)
    disabled:SetPoint("BOTTOMRIGHT", -3, 3)
    disabled:SetColorTexture(0.06, 0.05, 0.04, 0.18)
    button:SetDisabledTexture(disabled)

    local label = Style.Label(button, text or "", fontName or "GameFontNormalSmall")
    label:SetPoint("TOPLEFT", button, "TOPLEFT", 4, 0)
    label:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -4, 0)
    label:SetJustifyH("CENTER")
    label:SetJustifyV("MIDDLE")
    label:SetWordWrap(false)
    label:SetMaxLines(1)
    button.label = label

    local function UpdateState()
        label:SetAlpha(button:IsEnabled() and 1 or 0.45)
    end
    button:HookScript("OnEnable", UpdateState)
    button:HookScript("OnDisable", UpdateState)

    return button, label, paper
end

function Style.CreateDarkButton(parent, text, fontName)
    local btn, label, paper = Style.CreatePanelButton(parent, text, { 0.075, 0.058, 0.042, 1 }, fontName or "XiusLFGHeadingFont")
    Style.SetGradient(paper, "VERTICAL", 0.06, 0.048, 0.036, 1, 0.10, 0.08, 0.06, 1)
    label:SetTextColor(unpack(C.goldButtonText))
    return btn, label, paper
end

function Style.CreateWarmButton(parent, text, fontName)
    local btn, label, paper = Style.CreatePanelButton(parent, text, C.window, fontName or "XiusLFGHeadingFont")
    Style.SetGradient(paper, "VERTICAL", 0.12, 0.095, 0.073, 1, 0.18, 0.145, 0.107, 1)
    label:SetTextColor(unpack(C.goldButtonText))
    local function RestoreBorder()
        btn:SetBackdropBorderColor(unpack(C.panelBorder))
    end
    btn:HookScript("OnEnter", function(self)
        if self:IsEnabled() then
            self:SetBackdropBorderColor(0.95, 0.77, 0.44, 1)
        end
    end)
    btn:HookScript("OnLeave", RestoreBorder)
    btn:HookScript("OnHide", RestoreBorder)
    btn:HookScript("OnDisable", RestoreBorder)
    return btn, label, paper
end

function Style.CreateBurgundyButton(parent, text, fontName)
    Style.EnsureFonts()
    local btn, label, paper = Style.CreatePanelButton(parent, text, nil, fontName or "XiusLFGBurgundyButtonFont")
    Style.SetGradient(paper, "VERTICAL", 0.24, 0.032, 0.028, 1, 0.48, 0.085, 0.062, 1)
    label:SetTextColor(unpack(C.goldButtonText))
    label:SetPoint("TOPLEFT", btn, "TOPLEFT", 5, 0.5)
    label:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", -3, 0.5)
    return btn, label, paper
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

-- Has/Needs role toggles: stock tank/heal/dps glyphs sized to the label, not oval check/slash chrome.
function Style.CreateRoleFilterButton(parent, roleKey, iconSize)
    iconSize = iconSize or 22
    local btn = CreateFrame("Button", nil, parent)
    btn:SetSize(iconSize + 6, iconSize + 6)
    btn.roleKey = roleKey

    local hover = btn:CreateTexture(nil, "HIGHLIGHT")
    hover:SetAllPoints()
    hover:SetColorTexture(1, 0.82, 0.42, 0.18)

    local border = btn:CreateTexture(nil, "BACKGROUND")
    border:SetPoint("TOPLEFT", 1, -1)
    border:SetPoint("BOTTOMRIGHT", -1, 1)
    if Style.HasAtlas("UI-Frame-IconRing") then
        border:SetAtlas("UI-Frame-IconRing", false)
    else
        border:SetTexture("Interface\\Buttons\\UI-Quickslot2")
        border:SetTexCoord(0.2, 0.8, 0.2, 0.8)
    end
    border:SetVertexColor(0.55, 0.45, 0.30, 0.95)
    btn.border = border

    local icon = btn:CreateTexture(nil, "ARTWORK")
    icon:SetSize(iconSize, iconSize)
    icon:SetPoint("CENTER")
    Style.SetRoleGlyph(icon, roleKey, false)
    btn.icon = icon

    function btn:SetFilterState(state, disabled)
        if disabled then
            self:SetEnabled(false)
            self:SetAlpha(0.40)
            if self.icon.SetDesaturated then
                self.icon:SetDesaturated(true)
            end
            self.border:SetVertexColor(0.35, 0.30, 0.22, 0.80)
            return
        end
        self:SetEnabled(true)
        self:SetAlpha(1)
        if self.icon.SetDesaturated then
            self.icon:SetDesaturated(false)
        end
        if state == true then
            self.border:SetVertexColor(0.98, 0.82, 0.35, 1)
            self.icon:SetVertexColor(1, 1, 1, 1)
        else
            self.border:SetVertexColor(0.55, 0.45, 0.30, 0.95)
            self.icon:SetVertexColor(0.85, 0.85, 0.85, 1)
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

        if color then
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
    if Style.HasAtlas("!minimal-scrollbar-track-middle") then
        track:SetAtlas("!minimal-scrollbar-track-middle", false)
    else
        track:SetColorTexture(0.05, 0.04, 0.03, 0.7)
    end

    local thumb = slider:CreateTexture(nil, "ARTWORK")
    thumb:SetSize(width, 26)
    if opts.pillThumb then
        thumb:SetAlpha(0)
        local d = min(width, 5)
        local r = d / 2
        local inset = (width - d) / 2
        local tr, tg, tb = C.scrollThumb[1], C.scrollThumb[2], C.scrollThumb[3]
        local mid = slider:CreateTexture(nil, "ARTWORK")
        mid:SetPoint("TOPLEFT", thumb, "TOPLEFT", inset, -r)
        mid:SetPoint("BOTTOMRIGHT", thumb, "BOTTOMRIGHT", -inset, r)
        mid:SetColorTexture(tr, tg, tb, 1)
        for _, pt in ipairs({ "TOP", "BOTTOM" }) do
            local cap = slider:CreateTexture(nil, "ARTWORK")
            if Style.HasAtlas("CircleMask") then
                cap:SetAtlas("CircleMask", false)
            else
                cap:SetColorTexture(tr, tg, tb, 1)
            end
            cap:SetSize(d, d)
            cap:SetPoint(pt, thumb, pt)
            cap:SetVertexColor(tr, tg, tb, 1)
        end
    elseif Style.HasAtlas("minimal-scrollbar-small-thumb-middle") then
        thumb:SetAtlas("minimal-scrollbar-small-thumb-middle", false)
        thumb:SetVertexColor(unpack(C.scrollThumb))
    else
        thumb:SetColorTexture(unpack(C.scrollThumb))
    end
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
        local fraction = min(1, elapsed * wheelSpeed)
        local nextVal = value + (wheelTarget - value) * fraction
        if fraction == 1 or abs(wheelTarget - nextVal) < 0.5 then
            nextVal = wheelTarget
            StopWheel()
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
