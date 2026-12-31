--[[
    Xius LFG — Rides Finder UI
    Wide 2-pane Rides browser matching XiusLFG\UI\Browse.lua dimensions,
    Style.lua chrome, and XiusCore UI Style theme hooks. Shared by both the
    embedded LFGParentFrame tab and the standalone Middle-Click pop-out.
]]

local _, ns = ...
local Rides = ns.Rides
local Wire = Rides.Wire
local Model = Rides.FinderModel
local Style = ns.Style

local type = type
local pairs = pairs
local pcall = pcall
local tostring = tostring
local unpack = unpack
local floor = math.floor
local max = math.max
local min = math.min

local CreateFrame = CreateFrame
local UIParent = UIParent
local GameTooltip = GameTooltip
local InCombatLockdown = InCombatLockdown

local DEFAULT_W = 1000
local DEFAULT_H = 600
local HEADER_H = 30
local TOOLBAR_H = 42
local FOOTER_H = 46
local PANE_GAP = 10
local SCROLL_W = 9
local SCROLL_GAP = 2
local SCROLL_RESERVE = SCROLL_W + SCROLL_GAP + 1
local DRIVER_ROW_H = 44

local C = Style and Style.COLORS or {
    window = { 0.045, 0.036, 0.028, 1 },
    headerTop = { 0.11, 0.085, 0.062, 1 },
    headerBottom = { 0.065, 0.050, 0.036, 1 },
    headerRule = { 0.44, 0.33, 0.20, 0.80 },
    footerRule = { 0.45, 0.34, 0.20, 0.75 },
    footerBg = { 0.058, 0.045, 0.033, 0.96 },
    subFilterBg = { 0.070, 0.055, 0.040, 0.94 },
    subFilterRule = { 0.38, 0.28, 0.17, 0.72 },
    paneBg = { 0.022, 0.017, 0.013, 0.58 },
    paneBorder = { 0.42, 0.31, 0.19, 0.88 },
    panelBorder = { 0.56, 0.43, 0.26, 0.92 },
    panelBorderTexture = "Interface\\Tooltips\\UI-Tooltip-Border",
    rowRule = { 0.91, 0.77, 0.50, 0.10 },
    rowHover = { 1, 0.79, 0.51, 0.23 },
    rowSelected = { 0.83, 0.57, 0.30, 0.38 },
    rowMarker = { 0.97, 0.73, 0.38, 1 },
    textMuted = { 0.76, 0.70, 0.62 },
    inputBorder = { 0.44, 0.33, 0.21, 1 },
    inputBg = { 0.032, 0.025, 0.020, 1 },
    goldButtonText = { 0.95, 0.81, 0.51 },
}

local BADGE = {
    WUBER_BG = { 0.26, 0.19, 0.07, 0.95 },
    WUBER_TXT = { 1, 209 / 255, 0, 1 },
    WYFT_BG = { 0.08, 0.20, 0.28, 0.95 },
    WYFT_TXT = { 0.42, 0.82, 1, 1 },
    FRIEND_BG = { 0.06, 0.20, 0.19, 0.95 },
    FRIEND_TXT = { 0.25, 0.88, 0.82, 1 },
    FRIEND_TINT = { 0.06, 0.22, 0.21, 0.24 },
    GUILD_BG = { 0.06, 0.22, 0.07, 0.95 },
    GUILD_TXT = { 0.25, 1, 0.25, 1 },
    GUILD_TINT = { 0.06, 0.22, 0.07, 0.22 },
    RECENT_BG = { 0.07, 0.15, 0.26, 0.95 },
    RECENT_TXT = { 0.40, 0.70, 1, 1 },
    RECENT_TINT = { 0.07, 0.14, 0.25, 0.22 },
    SUMMON_BG = { 0.20, 0.10, 0.26, 0.95 },
    SUMMON_TXT = { 0.78, 0.56, 1, 1 },
    PORTAL_BG = { 0.08, 0.18, 0.32, 0.95 },
    PORTAL_TXT = { 0.45, 0.80, 1, 1 },
    EATS_BG = { 0.08, 0.22, 0.14, 0.95 },
    EATS_TXT = { 0.40, 0.95, 0.62, 1 },
    ONLINE = { 0.25, 0.90, 0.35, 1 },
    GOLD = { 1, 209 / 255, 0, 1 },
    MUTED = { 0.50, 0.50, 0.50, 1 },
}

local SERVICE_STYLES = {
    SUMMON = { bg = BADGE.SUMMON_BG, txt = BADGE.SUMMON_TXT, text = "SUMMON", width = 62, label = "Summon" },
    PORTAL = { bg = BADGE.PORTAL_BG, txt = BADGE.PORTAL_TXT, text = "PORTAL", width = 56, label = "Mage Portal" },
    EATS = { bg = BADGE.EATS_BG, txt = BADGE.EATS_TXT, text = "FOOD/WATER", width = 86, label = "Food & Water" },
}

local SERVICE_FILTER_ORDER = {
    { value = "ALL", text = "All" },
    { value = "SUMMON", text = "Summons" },
    { value = "PORTAL", text = "Portals" },
    { value = "EATS", text = "Food & Water" },
}

local MODE_PILL_ORDER = {
    { value = "SUMMON", text = "Summon" },
    { value = "PORTAL", text = "Portal" },
    { value = "EATS", text = "Food/Water" },
}

local TRUST_STYLES = {
    FRIEND = { bg = BADGE.FRIEND_BG, txt = BADGE.FRIEND_TXT, tint = BADGE.FRIEND_TINT, tip = "Trusted: Friend" },
    GUILD = { bg = BADGE.GUILD_BG, txt = BADGE.GUILD_TXT, tint = BADGE.GUILD_TINT, tip = "Trusted: Guild member" },
    RECENT = { bg = BADGE.RECENT_BG, txt = BADGE.RECENT_TXT, tint = BADGE.RECENT_TINT, tip = "Trusted: Recent group" },
}

local F = {}
local activePanels = setmetatable({}, { __mode = "k" })
local rowEntries = setmetatable({}, { __mode = "k" })
local standaloneFrame = nil
local dropMenu = nil
local dropCatcher = nil
local themeHooked = false

Rides.FINDER_DEFAULT_W = DEFAULT_W
Rides.FINDER_DEFAULT_H = DEFAULT_H

---------------------------------------------------------------------------
-- XiusCore Theme & Style.lua Helpers
---------------------------------------------------------------------------

function F.SettingsLib()
    return _G.XiusCoreSettingsLib or _G.XiusUISettingsLib
end

function F.IsClassicTheme()
    local Lib = F.SettingsLib()
    if Lib and Lib.IsClassicTheme then
        local ok, res = pcall(Lib.IsClassicTheme, Lib)
        if ok then
            return res and true or false
        end
    end
    return false
end

function F.PaintBox(frame, bg, border)
    if not frame or not frame.SetBackdrop then
        return
    end
    frame:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8X8",
        edgeFile = "Interface\\Buttons\\WHITE8X8",
        tile = false,
        edgeSize = 1,
        insets = { left = 1, right = 1, top = 1, bottom = 1 },
    })
    frame:SetBackdropColor(bg[1], bg[2], bg[3], bg[4] or 1)
    frame:SetBackdropBorderColor(border[1], border[2], border[3], border[4] or 1)
end

function F.ApplyOuterChrome(frame)
    if not frame or not frame.SetBackdrop then
        return
    end
    if ns.Fn and ns.Fn.GuardBackdrop then
        ns.Fn.GuardBackdrop(frame)
    end
    frame:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8X8",
        edgeFile = C.panelBorderTexture or "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = false,
        edgeSize = 12,
        insets = { left = 3, right = 3, top = 3, bottom = 3 },
    })
    frame:SetBackdropColor(C.window[1], C.window[2], C.window[3], C.window[4] or 0.97)
    frame:SetBackdropBorderColor(C.panelBorder[1], C.panelBorder[2], C.panelBorder[3], C.panelBorder[4] or 0.96)
end

function F.ApplyPanelTheme(panel)
    if not panel then
        return
    end
    local border = C.panelBorder
    local paneBorder = C.paneBorder
    if panel._isStandalone and panel._hostFrame then
        local Lib = F.SettingsLib()
        if Lib and Lib.ApplyFrameTheme then
            pcall(Lib.ApplyFrameTheme, Lib, panel._hostFrame, "panel", {
                darkBg = true,
                alpha = 0.96,
            })
        end
        F.ApplyOuterChrome(panel._hostFrame)
        panel._appliedCoreTheme = true
    elseif panel.SetBackdropBorderColor then
        panel:SetBackdropBorderColor(unpack(border))
    end
    if panel.leftPane and panel.leftPane.SetBackdropBorderColor then
        panel.leftPane:SetBackdropBorderColor(unpack(paneBorder))
    end
    if panel.rightPane and panel.rightPane.SetBackdropBorderColor then
        panel.rightPane:SetBackdropBorderColor(unpack(paneBorder))
    end
end

function F.RegisterThemeHook()
    if themeHooked then
        return
    end
    local Lib = F.SettingsLib()
    if Lib and Lib.RegisterThemeCallback then
        themeHooked = true
        pcall(Lib.RegisterThemeCallback, Lib, "XiusLFG_Rides", function()
            for p in pairs(activePanels) do
                F.ApplyPanelTheme(p)
            end
        end)
    end
end

function F.SetTooltip(widget, title, body)
    if not widget or not body then
        return
    end
    widget:HookScript("OnEnter", function(self)
        if not GameTooltip then
            return
        end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        if title then
            GameTooltip:SetText(title, BADGE.GOLD[1], BADGE.GOLD[2], BADGE.GOLD[3])
            GameTooltip:AddLine(body, 1, 1, 1, true)
        else
            GameTooltip:SetText(body, 1, 1, 1, 1, true)
        end
        GameTooltip:Show()
    end)
    widget:HookScript("OnLeave", function()
        if GameTooltip then
            GameTooltip:Hide()
        end
    end)
end

function F.MakeInput(parent, h, placeholder)
    local box = CreateFrame("Frame", nil, parent, _G.BackdropTemplateMixin and "BackdropTemplate" or nil)
    box:SetHeight(h or 26)
    F.PaintBox(box, C.inputBg, C.inputBorder)

    local eb = CreateFrame("EditBox", nil, box)
    eb:SetPoint("TOPLEFT", box, "TOPLEFT", 8, -2)
    eb:SetPoint("BOTTOMRIGHT", box, "BOTTOMRIGHT", -8, 2)
    eb:SetAutoFocus(false)
    eb:SetFontObject("XiusLFGTextFont")
    eb:SetTextColor(1, 1, 1)

    local ph = Style.Label(box, placeholder or "", "XiusLFGListingActivityFont")
    ph:SetPoint("LEFT", box, "LEFT", 8, 0)
    ph:SetPoint("RIGHT", box, "RIGHT", -8, 0)
    ph:SetJustifyH("LEFT")
    ph:SetWordWrap(false)
    ph:SetTextColor(BADGE.MUTED[1], BADGE.MUTED[2], BADGE.MUTED[3])
    box.placeholder = ph
    box.editBox = eb

    eb:SetScript("OnEscapePressed", function(self)
        self:ClearFocus()
    end)
    eb:SetScript("OnEnterPressed", function(self)
        self:ClearFocus()
    end)
    eb:SetScript("OnEditFocusGained", function()
        box:SetBackdropBorderColor(BADGE.GOLD[1], BADGE.GOLD[2], BADGE.GOLD[3], 0.92)
    end)
    eb:SetScript("OnEditFocusLost", function()
        box:SetBackdropBorderColor(unpack(C.inputBorder))
    end)

    function box:SetValue(txt)
        local s = Wire.Text(txt) or ""
        if eb:GetText() ~= s then
            eb:SetText(s)
        end
        ph:SetShown(s == "")
    end

    return box, eb
end

function F.MakePaneFrame(parent, titleText)
    local pane = CreateFrame("Frame", nil, parent, _G.BackdropTemplateMixin and "BackdropTemplate" or nil)
    F.PaintBox(pane, C.paneBg, C.paneBorder)

    local header = CreateFrame("Frame", nil, pane)
    header:SetPoint("TOPLEFT", pane, "TOPLEFT", 1, -1)
    header:SetPoint("TOPRIGHT", pane, "TOPRIGHT", -1, -1)
    header:SetHeight(HEADER_H)

    local hFill = header:CreateTexture(nil, "BACKGROUND")
    hFill:SetAllPoints()
    Style.SetGradient(hFill, "VERTICAL",
        C.headerBottom[1], C.headerBottom[2], C.headerBottom[3], 1,
        C.headerTop[1], C.headerTop[2], C.headerTop[3], 1)

    local hRule = header:CreateTexture(nil, "BORDER")
    hRule:SetPoint("BOTTOMLEFT")
    hRule:SetPoint("BOTTOMRIGHT")
    hRule:SetHeight(1)
    hRule:SetColorTexture(unpack(C.headerRule))

    local title = Style.Label(header, titleText or "", "XiusLFGListingHeadingFont")
    title:SetPoint("LEFT", header, "LEFT", 10, 0)
    title:SetJustifyH("LEFT")
    title:SetWordWrap(false)
    pane.header = header
    pane.title = title
    return pane
end

function F.CloseDropdown()
    if dropMenu and dropMenu:IsShown() then
        dropMenu:Hide()
    end
    if dropCatcher and dropCatcher:IsShown() then
        dropCatcher:Hide()
    end
end

function F.FilterLabel(value)
    if value == "WUBER" then
        return "Wuber / Open Market"
    elseif value == "WYFT" then
        return "Wyft"
    end
    return "All Networks"
end

function F.NetworkLabel(value)
    if value == "WYFT" then
        return "Wyft"
    end
    return "Wuber / Open Market"
end

function F.OpenFilterDropdown(anchorBtn, onPick)
    if dropMenu and dropMenu:IsShown() then
        F.CloseDropdown()
        return
    end
    F.CloseDropdown()
    local wuber, wyft = Model.EnabledNetworks()
    local items = {}
    if wuber and wyft then
        items[#items + 1] = { value = "ALL", text = "All Networks" }
    end
    if wuber then
        items[#items + 1] = { value = "WUBER", text = "Wuber / Open Market" }
    end
    if wyft then
        items[#items + 1] = { value = "WYFT", text = "Wyft" }
    end
    if #items == 0 then
        items[1] = { value = "ALL", text = "All Networks" }
    end

    if not dropMenu then
        dropCatcher = CreateFrame("Button", nil, UIParent)
        dropCatcher:SetAllPoints(UIParent)
        dropCatcher:SetFrameStrata("FULLSCREEN_DIALOG")
        dropCatcher:SetScript("OnClick", F.CloseDropdown)
        dropCatcher:Hide()

        dropMenu = CreateFrame("Frame", nil, UIParent, _G.BackdropTemplateMixin and "BackdropTemplate" or nil)
        dropMenu:SetFrameStrata("TOOLTIP")
        dropMenu:SetToplevel(true)
        dropMenu:SetClampedToScreen(true)
        F.PaintBox(dropMenu, C.window, C.panelBorder)
        dropMenu:SetScript("OnHide", function()
            if dropCatcher then
                dropCatcher:Hide()
            end
        end)
        dropMenu.choices = {}
    end

    local width = max(184, floor((anchorBtn:GetWidth() or 184) + 0.5))
    dropMenu:SetSize(width, max(28, #items * 24 + 8))
    dropMenu:ClearAllPoints()
    dropMenu:SetPoint("TOPLEFT", anchorBtn, "BOTTOMLEFT", 0, -2)
    dropMenu:SetFrameLevel((anchorBtn:GetFrameLevel() or 1) + 40)

    local current = Model.NormalizeFilter()
    for i = #items + 1, #dropMenu.choices do
        dropMenu.choices[i]:Hide()
    end
    for i = 1, #items do
        local entry = items[i]
        local chosen = (entry.value == current)
        local choice = dropMenu.choices[i]
        if not choice then
            choice = CreateFrame("Button", nil, dropMenu)
            choice:SetHeight(22)
            local bg = choice:CreateTexture(nil, "BACKGROUND")
            bg:SetAllPoints()
            choice.bg = bg
            local fs = Style.Label(choice, "", "XiusLFGTextFont")
            fs:SetPoint("LEFT", 8, 0)
            fs:SetPoint("RIGHT", -6, 0)
            fs:SetJustifyH("LEFT")
            fs:SetWordWrap(false)
            choice.fs = fs
            choice:SetScript("OnEnter", function(c)
                c.bg:SetColorTexture(unpack(C.rowHover))
            end)
            choice:SetScript("OnLeave", function(c)
                if c.chosen then
                    c.bg:SetColorTexture(unpack(C.rowSelected))
                else
                    c.bg:SetColorTexture(0, 0, 0, 0)
                end
            end)
            dropMenu.choices[i] = choice
        end
        choice.chosen = chosen
        choice:ClearAllPoints()
        choice:SetPoint("TOPLEFT", dropMenu, "TOPLEFT", 4, -4 - ((i - 1) * 24))
        choice:SetPoint("TOPRIGHT", dropMenu, "TOPRIGHT", -4, -4 - ((i - 1) * 24))
        choice.fs:SetText(entry.text)
        if chosen then
            choice.fs:SetTextColor(BADGE.GOLD[1], BADGE.GOLD[2], BADGE.GOLD[3])
            choice.bg:SetColorTexture(unpack(C.rowSelected))
        else
            choice.fs:SetTextColor(1, 1, 1)
            choice.bg:SetColorTexture(0, 0, 0, 0)
        end
        choice:SetScript("OnClick", function()
            Model.SetFilter(entry.value)
            F.CloseDropdown()
            if onPick then
                onPick(entry.value)
            end
        end)
        choice:Show()
    end
    dropCatcher:Show()
    dropMenu:Show()
end

function F.OpenSettings()
    if ns.Options and ns.Options.Open then
        ns.Options.Open("rides")
        return
    end
    local Lib = F.SettingsLib()
    if Lib and Lib.OpenModule then
        pcall(Lib.OpenModule, Lib, "LFG", "rides")
    end
end

function F.MakeFormRow(parent, y, labelText, placeholder, tooltipText)
    local row = CreateFrame("Frame", nil, parent)
    row:SetHeight(24)
    row:SetPoint("TOPLEFT", parent, "TOPLEFT", 12, y)
    row:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -12, y)

    local lbl = Style.Label(row, labelText, "XiusLFGTextFont")
    lbl:SetPoint("LEFT", row, "LEFT", 0, 0)
    lbl:SetWidth(124)
    lbl:SetJustifyH("LEFT")
    lbl:SetWordWrap(false)
    lbl:SetTextColor(0.88, 0.85, 0.78)
    row.label = lbl

    local box, eb = F.MakeInput(row, 24, placeholder)
    box:SetPoint("LEFT", lbl, "RIGHT", 8, 0)
    box:SetPoint("RIGHT", row, "RIGHT", 0, 0)

    if tooltipText then
        F.SetTooltip(eb, labelText, tooltipText)
        F.SetTooltip(box, labelText, tooltipText)
    end
    return box, eb, row
end

function F.MakeEatsItemRow(parent, y, labelText, rankKey, stacksKey, panel)
    local row = CreateFrame("Frame", nil, parent)
    row:SetHeight(24)
    row:SetPoint("TOPLEFT", parent, "TOPLEFT", 12, y)
    row:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -12, y)

    local lbl = Style.Label(row, labelText, "XiusLFGTextFont")
    lbl:SetPoint("LEFT", row, "LEFT", 0, 0)
    lbl:SetWidth(124)
    lbl:SetJustifyH("LEFT")
    lbl:SetWordWrap(false)
    lbl:SetTextColor(0.88, 0.85, 0.78)

    local rankBtn, rankLbl = Style.CreateDarkButton(row, "Rank 7", "GameFontHighlightSmall")
    rankBtn:SetSize(74, 22)
    rankBtn:SetPoint("LEFT", lbl, "RIGHT", 8, 0)
    F.SetTooltip(rankBtn, labelText .. " Rank", "Click to cycle conjured rank (R1-R7).")
    rankBtn:SetScript("OnClick", function()
        local cur = Wire.Number(Rides.Form[rankKey], 7) or 7
        Rides.Form[rankKey] = (cur % 7) + 1
        panel:Refresh()
    end)

    local minusBtn = Style.CreateDarkButton(row, "-", "GameFontNormalSmall")
    minusBtn:SetSize(24, 22)
    minusBtn:SetPoint("LEFT", rankBtn, "RIGHT", 8, 0)
    minusBtn:SetScript("OnClick", function()
        local cur = Wire.Number(Rides.Form[stacksKey], 6) or 0
        Rides.Form[stacksKey] = max(0, cur - 1)
        panel:Refresh()
    end)

    local stacksFS = Style.Label(row, "0 stacks", "XiusLFGTextFont")
    stacksFS:SetWidth(68)
    stacksFS:SetPoint("LEFT", minusBtn, "RIGHT", 6, 0)
    stacksFS:SetJustifyH("CENTER")

    local plusBtn = Style.CreateDarkButton(row, "+", "GameFontNormalSmall")
    plusBtn:SetSize(24, 22)
    plusBtn:SetPoint("LEFT", stacksFS, "RIGHT", 6, 0)
    plusBtn:SetScript("OnClick", function()
        local cur = Wire.Number(Rides.Form[stacksKey], 6) or 0
        local otherKey = (stacksKey == "eatsWaterStacks") and "eatsFoodStacks" or "eatsWaterStacks"
        local other = Wire.Number(Rides.Form[otherKey], 6) or 0
        if cur + other < Wire.EATS_MAX_STACKS then
            Rides.Form[stacksKey] = cur + 1
        end
        panel:Refresh()
    end)

    row.rankBtn = rankBtn
    row.rankLbl = rankLbl
    row.stacksFS = stacksFS
    row:Hide()
    return row
end

function F.ParseAndFormatFare(box, key, optional)
    local raw = Wire.Text(box.editBox:GetText())
    if not raw then
        return
    end
    if optional and raw:match("^%s*$") then
        Rides.Form[key] = ""
        Rides.InvalidFare[key] = nil
        box:SetValue("")
        return
    end
    local copper = Wire.ParseFare(raw)
    if not copper then
        Rides.InvalidFare[key] = true
        box:SetBackdropBorderColor(0.90, 0.25, 0.22, 1)
        Rides.status = "Invalid fare format. Example: 2g5s10c, 1g, or 50s."
        return
    end
    Rides.Form[key] = Wire.FormatFare(copper)
    if key == "fare" then
        Rides.Form.fareCopper = copper
    end
    Rides.InvalidFare[key] = nil
    box:SetValue(Rides.Form[key])
end

---------------------------------------------------------------------------
-- Left Pane: Default Locations + Combined Open Drivers List
---------------------------------------------------------------------------

function F.BuildLeftPane(panel, leftPane)
    local fareCol = Style.Label(leftPane.header, "Fare", "XiusLFGListingActivityFont")
    fareCol:SetPoint("RIGHT", leftPane.header, "RIGHT", -16, 0)
    fareCol:SetTextColor(unpack(C.textMuted))

    local locCol = Style.Label(leftPane.header, "Location", "XiusLFGListingActivityFont")
    locCol:SetPoint("RIGHT", fareCol, "LEFT", -28, 0)
    locCol:SetTextColor(unpack(C.textMuted))

    -- Service-type filter strip (All / Summons / Portals / Food & Water)
    local svcBar = CreateFrame("Frame", nil, leftPane)
    svcBar:SetPoint("TOPLEFT", leftPane.header, "BOTTOMLEFT", 0, 0)
    svcBar:SetPoint("TOPRIGHT", leftPane.header, "BOTTOMRIGHT", 0, 0)
    svcBar:SetHeight(28)
    local svcBg = svcBar:CreateTexture(nil, "BACKGROUND")
    svcBg:SetAllPoints()
    svcBg:SetColorTexture(unpack(C.subFilterBg))
    local svcRule = svcBar:CreateTexture(nil, "BORDER")
    svcRule:SetPoint("BOTTOMLEFT")
    svcRule:SetPoint("BOTTOMRIGHT")
    svcRule:SetHeight(1)
    svcRule:SetColorTexture(unpack(C.subFilterRule))
    panel.svcBar = svcBar
    panel.svcButtons = {}
    for i = 1, #SERVICE_FILTER_ORDER do
        local opt = SERVICE_FILTER_ORDER[i]
        local btn = Style.CreateDarkButton(svcBar, opt.text, "GameFontHighlightSmall")
        btn:SetHeight(20)
        btn._serviceValue = opt.value
        btn:SetScript("OnClick", function()
            Model.SetService(opt.value)
            panel:Refresh()
        end)
        panel.svcButtons[i] = btn
    end

    -- Default Locations sub-bar (cleanly unclipped 2-column chip grid)
    local locSection = CreateFrame("Frame", nil, leftPane)
    locSection:SetPoint("TOPLEFT", svcBar, "BOTTOMLEFT", 0, 0)
    locSection:SetPoint("TOPRIGHT", svcBar, "BOTTOMRIGHT", 0, 0)
    local locBg = locSection:CreateTexture(nil, "BACKGROUND")
    locBg:SetAllPoints()
    locBg:SetColorTexture(unpack(C.subFilterBg))
    local locRule = locSection:CreateTexture(nil, "BORDER")
    locRule:SetPoint("BOTTOMLEFT")
    locRule:SetPoint("BOTTOMRIGHT")
    locRule:SetHeight(1)
    locRule:SetColorTexture(unpack(C.subFilterRule))

    local locTitle = Style.Label(locSection, "Default Locations", "XiusLFGListingActivityFont")
    locTitle:SetPoint("TOPLEFT", locSection, "TOPLEFT", 10, -6)
    locTitle:SetTextColor(BADGE.GOLD[1], BADGE.GOLD[2], BADGE.GOLD[3])

    local clearBtn = Style.CreateDarkButton(locSection, "Clear", "GameFontNormalSmall")
    clearBtn:SetSize(56, 18)
    clearBtn:SetPoint("TOPRIGHT", locSection, "TOPRIGHT", -10, -4)
    clearBtn:Hide()
    clearBtn:SetScript("OnClick", function()
        Model.SetSearch("")
        panel:Refresh()
    end)
    panel.clearLocBtn = clearBtn

    local locs = Model.Locations()
    panel.locButtons = {}
    local rowsNeeded = floor((#locs + 1) / 2)
    local locGridH = rowsNeeded * 26 + 4
    locSection:SetHeight(24 + locGridH + 6)

    local locHost = CreateFrame("Frame", nil, locSection)
    locHost:SetPoint("TOPLEFT", locSection, "TOPLEFT", 10, -24)
    locHost:SetPoint("TOPRIGHT", locSection, "TOPRIGHT", -10, -24)
    locHost:SetHeight(locGridH)
    panel.locHost = locHost

    for i = 1, #locs do
        local name = locs[i]
        local pill = Style.CreateDarkButton(locHost, name, "GameFontHighlightSmall")
        pill:SetSize(210, 22)
        pill._locName = name
        pill:SetScript("OnClick", function()
            Model.SelectLocation(name)
            panel:Refresh()
        end)
        panel.locButtons[i] = pill
    end

    -- Minimal ScrollFrame matching Browse.lua
    local scroll, content, slider = Style.CreateMinimalScroll(leftPane, {
        width = SCROLL_W,
        gap = SCROLL_GAP,
        wheelStep = 64,
        wheelSpeed = 22,
    })
    scroll:SetPoint("TOPLEFT", locSection, "BOTTOMLEFT", 2, -2)
    scroll:SetPoint("BOTTOMRIGHT", leftPane, "BOTTOMRIGHT", -SCROLL_RESERVE - 2, 2)
    panel.scroll = scroll
    panel.scrollContent = content
    panel.slider = slider

    local emptyFS = Style.Label(scroll, "No open drivers found.\nClick Find Drivers to scan enabled networks.", "XiusLFGTextFont")
    emptyFS:SetPoint("TOP", scroll, "TOP", 0, -24)
    emptyFS:SetWidth(360)
    emptyFS:SetJustifyH("CENTER")
    emptyFS:SetTextColor(unpack(C.textMuted))
    emptyFS:Hide()
    panel.emptyFS = emptyFS

    panel.driverRows = {}
end

function F.AcquireDriverRow(panel, index)
    local row = panel.driverRows[index]
    if row then
        return row
    end
    row = CreateFrame("Button", nil, panel.scrollContent)
    row:SetHeight(DRIVER_ROW_H)

    local trustBg = row:CreateTexture(nil, "BACKGROUND", nil, -1)
    trustBg:SetAllPoints()
    trustBg:Hide()
    row.trustBg = trustBg

    local selBg = row:CreateTexture(nil, "BACKGROUND")
    selBg:SetAllPoints()
    selBg:SetColorTexture(unpack(C.rowSelected))
    selBg:Hide()
    row.selBg = selBg

    local trustBar = row:CreateTexture(nil, "ARTWORK")
    trustBar:SetPoint("TOPLEFT", row, "TOPLEFT", 0, -1)
    trustBar:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 0, 1)
    trustBar:SetWidth(2)
    trustBar:Hide()
    row.trustBar = trustBar

    local marker = row:CreateTexture(nil, "ARTWORK", nil, 1)
    marker:SetPoint("TOPLEFT", row, "TOPLEFT", 0, -1)
    marker:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 0, 1)
    marker:SetWidth(2)
    marker:SetColorTexture(unpack(C.rowMarker))
    marker:Hide()
    row.marker = marker

    local hl = row:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(unpack(C.rowHover))

    local rule = row:CreateTexture(nil, "BORDER")
    rule:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 8, 0)
    rule:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", -8, 0)
    rule:SetHeight(1)
    rule:SetColorTexture(unpack(C.rowRule))

    local destFS = Style.Label(row, "", "XiusLFGTextFont")
    destFS:SetPoint("TOPLEFT", row, "TOPLEFT", 10, -5)
    destFS:SetPoint("TOPRIGHT", row, "TOPRIGHT", -88, -5)
    destFS:SetJustifyH("LEFT")
    destFS:SetWordWrap(false)
    destFS:SetTextColor(1, 1, 1)
    row.destFS = destFS

    local fareFS = Style.Label(row, "", "XiusLFGHeadingFont")
    fareFS:SetPoint("TOPRIGHT", row, "TOPRIGHT", -10, -5)
    fareFS:SetJustifyH("RIGHT")
    fareFS:SetTextColor(BADGE.GOLD[1], BADGE.GOLD[2], BADGE.GOLD[3])
    row.fareFS = fareFS

    local peerFS = Style.Label(row, "", "XiusLFGListingActivityFont")
    peerFS:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 10, 6)
    peerFS:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", -126, 6)
    peerFS:SetJustifyH("LEFT")
    peerFS:SetWordWrap(false)
    peerFS:SetTextColor(BADGE.MUTED[1], BADGE.MUTED[2], BADGE.MUTED[3])
    row.peerFS = peerFS

    local badge = CreateFrame("Frame", nil, row, _G.BackdropTemplateMixin and "BackdropTemplate" or nil)
    badge:SetSize(54, 16)
    badge:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", -10, 5)
    F.PaintBox(badge, BADGE.WUBER_BG, BADGE.WUBER_TXT)
    local badgeFS = Style.Label(badge, "WUBER", "GameFontHighlightSmall")
    badgeFS:SetPoint("CENTER", 0, 0)
    badge.fs = badgeFS
    row.badge = badge

    local svcBadge = CreateFrame("Frame", nil, row, _G.BackdropTemplateMixin and "BackdropTemplate" or nil)
    svcBadge:SetSize(62, 16)
    svcBadge:SetPoint("RIGHT", badge, "LEFT", -4, 0)
    F.PaintBox(svcBadge, BADGE.SUMMON_BG, BADGE.SUMMON_TXT)
    local svcFS = Style.Label(svcBadge, "SUMMON", "GameFontHighlightSmall")
    svcFS:SetPoint("CENTER", 0, 0)
    svcBadge.fs = svcFS
    row.svcBadge = svcBadge

    local trustBadge = CreateFrame("Frame", nil, row, _G.BackdropTemplateMixin and "BackdropTemplate" or nil)
    trustBadge:SetSize(52, 16)
    trustBadge:SetPoint("RIGHT", svcBadge, "LEFT", -4, 0)
    F.PaintBox(trustBadge, BADGE.FRIEND_BG, BADGE.FRIEND_TXT)
    local trustFS = Style.Label(trustBadge, "", "GameFontHighlightSmall")
    trustFS:SetPoint("CENTER", 0, 0)
    trustBadge.fs = trustFS
    trustBadge:Hide()
    row.trustBadge = trustBadge

    row:SetScript("OnClick", function(self)
        if self._entryKey and Model.SelectDriver(self._entryKey) then
            panel:Refresh()
        end
    end)
    row:SetScript("OnEnter", function(self)
        local e = rowEntries[self]
        if not (e and GameTooltip) then
            return
        end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(e.destination, 1, 1, 1)
        local st = SERVICE_STYLES[e.serviceType] or SERVICE_STYLES.SUMMON
        GameTooltip:AddDoubleLine("Service", st.label, 0.75, 0.75, 0.75, st.txt[1], st.txt[2], st.txt[3])
        GameTooltip:AddDoubleLine(e.serviceType == "EATS" and "Mage" or "Driver", e.peer, 0.75, 0.75, 0.75, 1, 1, 1)
        GameTooltip:AddDoubleLine("Fare", e.fare, 0.75, 0.75, 0.75, BADGE.GOLD[1], BADGE.GOLD[2], BADGE.GOLD[3])
        GameTooltip:AddDoubleLine("Network", F.NetworkLabel(e.prefix), 0.75, 0.75, 0.75, 0.9, 0.9, 0.9)
        if e.serviceType == "EATS" then
            local wTxt = e.water == "r" and "Ready" or tostring(e.water or 0)
            local fTxt = e.food == "r" and "Ready" or tostring(e.food or 0)
            GameTooltip:AddDoubleLine("Stock (W / F)", wTxt .. " / " .. fTxt, 0.75, 0.75, 0.75, 0.8, 0.95, 0.85)
        end
        local ts = e.trust and TRUST_STYLES[e.trust]
        if ts then
            local tipText = ts.tip
            if e.trust == "RECENT" and e.trustSeen then
                local age = Model.FormatRelativeAge(e.trustSeen)
                if age then
                    tipText = "Trusted: Grouped " .. age
                end
            end
            GameTooltip:AddLine(tipText, ts.txt[1], ts.txt[2], ts.txt[3])
        end
        GameTooltip:Show()
    end)
    row:SetScript("OnLeave", function()
        if GameTooltip then
            GameTooltip:Hide()
        end
    end)

    panel.driverRows[index] = row
    return row
end

---------------------------------------------------------------------------
-- Right Pane: Custom Ride Request & Drive Panel
---------------------------------------------------------------------------

function F.BuildRightPane(panel, rightPane)
    if rightPane.SetClipsChildren then
        rightPane:SetClipsChildren(true)
    end
    local host = CreateFrame("Frame", nil, rightPane)
    host:SetPoint("TOPLEFT", rightPane.header, "BOTTOMLEFT", 0, 0)
    host:SetPoint("BOTTOMRIGHT", rightPane, "BOTTOMRIGHT", 0, 0)

    local reqHead = Style.Label(host, "Custom Ride Request", "XiusLFGListingHeadingFont")
    reqHead:SetPoint("TOPLEFT", host, "TOPLEFT", 12, -8)
    reqHead:SetTextColor(BADGE.GOLD[1], BADGE.GOLD[2], BADGE.GOLD[3])
    panel.reqHead = reqHead

    panel.reqModeBtns = {}
    for i = #MODE_PILL_ORDER, 1, -1 do
        local opt = MODE_PILL_ORDER[i]
        local b = Style.CreateDarkButton(host, opt.text, "GameFontHighlightSmall")
        b:SetSize(opt.value == "EATS" and 72 or 56, 18)
        if i == #MODE_PILL_ORDER then
            b:SetPoint("TOPRIGHT", host, "TOPRIGHT", -12, -6)
        else
            b:SetPoint("RIGHT", panel.reqModeBtns[i + 1], "LEFT", -4, 0)
        end
        b._modeValue = opt.value
        b:SetScript("OnClick", function()
            Rides.Form.serviceType = opt.value
            panel:Refresh()
        end)
        panel.reqModeBtns[i] = b
    end

    local peerBox, peerEB, peerRow = F.MakeFormRow(host, -28, "Driver", "Driver whisper name...",
        "Enter the provider's full whisper name, or click a listing row on the left.")
    peerEB:SetScript("OnTextChanged", function(self, userInput)
        peerBox.placeholder:SetShown((self:GetText() or "") == "")
        if userInput then
            Rides.Form.peer = Wire.Text(self:GetText()) or ""
        end
    end)
    panel.peerBox = peerBox
    panel.peerRow = peerRow

    local destBox, destEB, destRow = F.MakeFormRow(host, -56, "Destination", "Destination (e.g. Stormwind)...",
        "Use the destination advertised by the driver, or click a Default Location on the left.")
    destEB:SetScript("OnTextChanged", function(self, userInput)
        destBox.placeholder:SetShown((self:GetText() or "") == "")
        if userInput then
            Rides.Form.destination = Wire.Text(self:GetText()) or ""
        end
    end)
    panel.destBox = destBox
    panel.destRow = destRow

    local fareBox, fareEB, fareRow = F.MakeFormRow(host, -84, "Maximum fare", "1g",
        "Example: 2g5s10c, 1g, or 50s. An acceptance above this amount is declined.")
    fareEB:SetScript("OnTextChanged", function(self, userInput)
        fareBox.placeholder:SetShown((self:GetText() or "") == "")
        if userInput then
            Rides.Form.fare = Wire.Text(self:GetText()) or ""
        end
    end)
    fareEB:SetScript("OnEditFocusLost", function()
        fareBox:SetBackdropBorderColor(unpack(C.inputBorder))
        F.ParseAndFormatFare(fareBox, "fare", false)
    end)
    panel.fareBox = fareBox
    panel.fareRow = fareRow

    local offerBox, offerEB, offerRow = F.MakeFormRow(host, -112, "Optional offer", "Leave blank for requested fare...",
        "Example: 2g5s10c. Leave blank to send the requested fare without a separate offer.")
    offerEB:SetScript("OnTextChanged", function(self, userInput)
        offerBox.placeholder:SetShown((self:GetText() or "") == "")
        if userInput then
            Rides.Form.offer = Wire.Text(self:GetText()) or ""
        end
    end)
    offerEB:SetScript("OnEditFocusLost", function()
        offerBox:SetBackdropBorderColor(unpack(C.inputBorder))
        F.ParseAndFormatFare(offerBox, "offer", true)
    end)
    panel.offerBox = offerBox
    panel.offerRow = offerRow

    -- Food & Water dynamic rows (share y = -56, -84, -112 when serviceType == "EATS")
    panel.eatsWaterRow = F.MakeEatsItemRow(host, -56, "Water", "eatsWaterRank", "eatsWaterStacks", panel)
    panel.eatsFoodRow = F.MakeEatsItemRow(host, -84, "Food", "eatsFoodRank", "eatsFoodStacks", panel)
    local eatsFeeBox, eatsFeeEB, eatsFeeRow = F.MakeFormRow(host, -112, "Order fee", "50s",
        "Example: 2g5s10c or 50s. Paid in the trade window when the Mage delivers.")
    eatsFeeEB:SetScript("OnTextChanged", function(self, userInput)
        eatsFeeBox.placeholder:SetShown((self:GetText() or "") == "")
        if userInput then
            Rides.Form.eatsFee = Wire.Text(self:GetText()) or ""
        end
    end)
    eatsFeeEB:SetScript("OnEditFocusLost", function()
        eatsFeeBox:SetBackdropBorderColor(unpack(C.inputBorder))
        F.ParseAndFormatFare(eatsFeeBox, "eatsFee", false)
    end)
    eatsFeeRow:Hide()
    panel.eatsFeeBox = eatsFeeBox
    panel.eatsFeeRow = eatsFeeRow

    local netRow = CreateFrame("Frame", nil, host)
    netRow:SetHeight(24)
    netRow:SetPoint("TOPLEFT", host, "TOPLEFT", 12, -140)
    netRow:SetPoint("TOPRIGHT", host, "TOPRIGHT", -12, -140)

    local netLbl = Style.Label(netRow, "Network", "XiusLFGTextFont")
    netLbl:SetPoint("LEFT", netRow, "LEFT", 0, 0)
    netLbl:SetWidth(124)
    netLbl:SetJustifyH("LEFT")
    netLbl:SetTextColor(0.88, 0.85, 0.78)

    local netBtn, netBtnLbl = Style.CreateDarkButton(netRow, F.NetworkLabel(Rides.Form.network), "XiusLFGTextFont")
    netBtn:SetHeight(24)
    netBtn:SetPoint("LEFT", netLbl, "RIGHT", 8, 0)
    netBtn:SetPoint("RIGHT", netRow, "RIGHT", 0, 0)
    F.SetTooltip(netBtn, "Target Network", "Matches the selected listing card automatically. Click to switch for custom requests.")
    netBtn:SetScript("OnClick", function()
        local wuber, wyft = Model.EnabledNetworks()
        if wuber and wyft then
            Rides.Form.network = (Rides.Form.network == "WUBER") and "WYFT" or "WUBER"
        elseif wuber then
            Rides.Form.network = "WUBER"
        elseif wyft then
            Rides.Form.network = "WYFT"
        end
        panel:Refresh()
    end)
    panel.reqNetBtn = netBtn
    panel.reqNetLbl = netBtnLbl

    local sendBtn, sendBtnLbl = Style.CreateBurgundyButton(host, "Send Request", "XiusLFGHeadingFont")
    sendBtn:SetHeight(26)
    sendBtn:SetPoint("TOPLEFT", host, "TOPLEFT", 12, -168)
    sendBtn:SetPoint("TOPRIGHT", host, "TOPRIGHT", -12, -168)
    sendBtn:SetScript("OnClick", function()
        if Rides.Form.serviceType == "EATS" then
            F.ParseAndFormatFare(eatsFeeBox, "eatsFee", false)
            if Rides.InvalidFare.eatsFee then
                panel:Refresh()
                return
            end
            local wRank = Wire.Number(Rides.Form.eatsWaterRank, 7) or 7
            local fRank = Wire.Number(Rides.Form.eatsFoodRank, 7) or 7
            local wStacks = Wire.Number(Rides.Form.eatsWaterStacks, 6) or 0
            local fStacks = Wire.Number(Rides.Form.eatsFoodStacks, 6) or 0
            local feeCopper = Wire.ParseFare(Rides.Form.eatsFee)
            Rides.OrderEats(Rides.Form.network, Rides.Form.peer,
                Wire.EATS_WATER[wRank], wStacks, Wire.EATS_FOOD[fRank], fStacks, feeCopper)
            panel:Refresh()
            return
        end
        F.ParseAndFormatFare(fareBox, "fare", false)
        F.ParseAndFormatFare(offerBox, "offer", true)
        if Rides.InvalidFare.fare or Rides.InvalidFare.offer then
            panel:Refresh()
            return
        end
        local fareCopper = Wire.ParseFare(Rides.Form.fare)
        local offerCopper = (Rides.Form.offer and Rides.Form.offer ~= "") and Wire.ParseFare(Rides.Form.offer) or nil
        Rides.Request(Rides.Form.network, Rides.Form.peer, Rides.Form.destination, fareCopper, offerCopper)
        panel:Refresh()
    end)
    panel.sendBtn = sendBtn
    panel.sendBtnLbl = sendBtnLbl

    local activeBar = CreateFrame("Frame", nil, host, _G.BackdropTemplateMixin and "BackdropTemplate" or nil)
    activeBar:SetHeight(42)
    activeBar:SetPoint("TOPLEFT", sendBtn, "BOTTOMLEFT", 0, -4)
    activeBar:SetPoint("TOPRIGHT", sendBtn, "BOTTOMRIGHT", 0, -4)
    F.PaintBox(activeBar, C.subFilterBg, C.panelBorder)
    activeBar:Hide()

    local activeFS = Style.Label(activeBar, "", "XiusLFGListingActivityFont")
    activeFS:SetPoint("TOPLEFT", activeBar, "TOPLEFT", 8, -4)
    activeFS:SetPoint("TOPRIGHT", activeBar, "TOPRIGHT", -8, -4)
    activeFS:SetJustifyH("LEFT")
    activeFS:SetWordWrap(false)
    activeBar.statusFS = activeFS

    local cancelBtn = Style.CreateDarkButton(activeBar, "Cancel", "GameFontNormalSmall")
    cancelBtn:SetSize(72, 18)
    cancelBtn:SetPoint("BOTTOMLEFT", activeBar, "BOTTOMLEFT", 8, 4)
    cancelBtn:SetScript("OnClick", function()
        local activeRide, _, activeEats = Rides.State()
        if activeEats and (not activeRide or Rides.Form.serviceType == "EATS") then
            Rides.CancelEats()
        else
            Rides.Cancel()
        end
        panel:Refresh()
    end)
    local acceptBtn, acceptBtnLbl = Style.CreateDarkButton(activeBar, "Accepted", "GameFontNormalSmall")
    acceptBtn:SetSize(80, 18)
    acceptBtn:SetPoint("LEFT", cancelBtn, "RIGHT", 6, 0)
    acceptBtn:SetScript("OnClick", function()
        local activeRide, _, activeEats = Rides.State()
        if activeEats and (not activeRide or Rides.Form.serviceType == "EATS") then
            Rides.ConfirmEatsDelivery()
        else
            Rides.Acknowledge("Y")
        end
        panel:Refresh()
    end)
    local arrivedBtn = Style.CreateDarkButton(activeBar, "Arrived", "GameFontNormalSmall")
    arrivedBtn:SetSize(72, 18)
    arrivedBtn:SetPoint("LEFT", acceptBtn, "RIGHT", 6, 0)
    arrivedBtn:SetScript("OnClick", function()
        Rides.Acknowledge("L")
        panel:Refresh()
    end)
    activeBar.acceptBtnLbl = acceptBtnLbl
    activeBar.arrivedBtn = arrivedBtn
    panel.activeBar = activeBar

    -- Horizontal divider between Request and Drive (fits cleanly inside 406px host height)
    local hDiv = host:CreateTexture(nil, "ARTWORK")
    hDiv:SetHeight(1)
    hDiv:SetPoint("TOPLEFT", host, "TOPLEFT", 12, -246)
    hDiv:SetPoint("TOPRIGHT", host, "TOPRIGHT", -12, -246)
    hDiv:SetColorTexture(unpack(C.headerRule))

    local driveHead = Style.Label(host, "Drive", "XiusLFGListingHeadingFont")
    driveHead:SetPoint("TOPLEFT", hDiv, "BOTTOMLEFT", 0, -8)
    driveHead:SetTextColor(BADGE.GOLD[1], BADGE.GOLD[2], BADGE.GOLD[3])

    panel.drvModeBtns = {}
    for i = #MODE_PILL_ORDER, 1, -1 do
        local opt = MODE_PILL_ORDER[i]
        local b = Style.CreateDarkButton(host, opt.text, "GameFontHighlightSmall")
        b:SetSize(opt.value == "EATS" and 72 or 56, 18)
        if i == #MODE_PILL_ORDER then
            b:SetPoint("TOPRIGHT", hDiv, "BOTTOMRIGHT", 0, -6)
        else
            b:SetPoint("RIGHT", panel.drvModeBtns[i + 1], "LEFT", -4, 0)
        end
        b._modeValue = opt.value
        b:SetScript("OnClick", function()
            Rides.Form.driverServiceType = opt.value
            panel:Refresh()
        end)
        panel.drvModeBtns[i] = b
    end

    local drvDestBox, drvDestEB, drvDestRow = F.MakeFormRow(host, -276, "Advertised dest", "Destination to advertise...",
        "The destination displayed to riders on your enabled networks.")
    drvDestEB:SetScript("OnTextChanged", function(self, userInput)
        drvDestBox.placeholder:SetShown((self:GetText() or "") == "")
        if userInput then
            Rides.Form.driverDestination = Wire.Text(self:GetText()) or ""
        end
    end)
    panel.drvDestBox = drvDestBox
    panel.drvDestRow = drvDestRow

    local drvFareBox, drvFareEB, drvFareRow = F.MakeFormRow(host, -304, "Advertised fare", "1g",
        "Example: 2g5s10c. Wyft accepts 0c for summons; Food & Water requires at least 1c (default 50s); stock Wuber hides summon fares below 1g.")
    drvFareEB:SetScript("OnTextChanged", function(self, userInput)
        drvFareBox.placeholder:SetShown((self:GetText() or "") == "")
        if userInput then
            Rides.Form.driverFare = Wire.Text(self:GetText()) or ""
        end
    end)
    drvFareEB:SetScript("OnEditFocusLost", function()
        drvFareBox:SetBackdropBorderColor(unpack(C.inputBorder))
        F.ParseAndFormatFare(drvFareBox, "driverFare", false)
    end)
    panel.drvFareBox = drvFareBox
    panel.drvFareRow = drvFareRow

    local drvStatusFS = Style.Label(host, "Offline", "XiusLFGTextFont")
    drvStatusFS:SetPoint("TOPLEFT", host, "TOPLEFT", 12, -332)
    drvStatusFS:SetPoint("TOPRIGHT", host, "TOPRIGHT", -12, -332)
    drvStatusFS:SetJustifyH("LEFT")
    drvStatusFS:SetWordWrap(false)
    panel.drvStatusFS = drvStatusFS

    local adBtn = Style.CreateDarkButton(host, "[XRide] Ad", "GameFontHighlightSmall")
    adBtn:SetSize(88, 26)
    adBtn:SetPoint("TOPRIGHT", host, "TOPRIGHT", -12, -352)
    F.SetTooltip(adBtn, "Format Chat Ad", "Formats an [XRide] ad for your current service and opens chat input (never auto-spams).")
    adBtn:SetScript("OnClick", function()
        local svc = Rides.Form.driverServiceType or "SUMMON"
        local copper = Wire.ParseFare(Rides.Form.driverFare) or (svc == "EATS" and Wire.EATS_DEFAULT_FEE or 10000)
        local ad = Rides.FormatAd(svc, Rides.Form.driverDestination, copper)
        Rides.lastAd = ad
        if _G.ChatFrame_OpenChat then
            pcall(_G.ChatFrame_OpenChat, ad)
        else
            Rides.status = ad
        end
        panel:Refresh()
    end)
    panel.adBtn = adBtn

    local driveBtn, driveBtnLbl = Style.CreateWarmButton(host, "Go Online", "XiusLFGHeadingFont")
    driveBtn:SetHeight(26)
    driveBtn:SetPoint("TOPLEFT", host, "TOPLEFT", 12, -352)
    driveBtn:SetPoint("RIGHT", adBtn, "LEFT", -6, 0)
    driveBtn:SetScript("OnClick", function()
        local svc = Rides.Form.driverServiceType or "SUMMON"
        local _, activeDriver, _, activeEatsProvider = Rides.State()
        if svc == "EATS" then
            if activeEatsProvider then
                Rides.CloseEats()
            else
                F.ParseAndFormatFare(drvFareBox, "driverFare", false)
                if Rides.InvalidFare.driverFare then
                    panel:Refresh()
                    return
                end
                Rides.OpenEats(Wire.ParseFare(Rides.Form.driverFare))
            end
        else
            if activeDriver then
                Rides.Close()
            else
                F.ParseAndFormatFare(drvFareBox, "driverFare", false)
                if Rides.InvalidFare.driverFare then
                    panel:Refresh()
                    return
                end
                if not Rides.Open(Rides.Form.driverDestination, Wire.ParseFare(Rides.Form.driverFare), svc) then
                    Rides.status = "Enter a destination and a valid fare."
                end
            end
        end
        panel:Refresh()
    end)
    panel.driveBtn = driveBtn
    panel.driveBtnLbl = driveBtnLbl
end

---------------------------------------------------------------------------
-- Shared Wide 2-Pane Rides Builder (Embedded Tab & Standalone Pop-Out)
---------------------------------------------------------------------------

function Rides.BuildFinder(parent, _, isStandalone)
    Style.EnsureFonts()
    F.RegisterThemeHook()

    local panel = CreateFrame("Frame", nil, parent, _G.BackdropTemplateMixin and "BackdropTemplate" or nil)
    panel._isStandalone = isStandalone and true or false
    panel._hostFrame = parent
    panel._usesStyleChrome = true
    panel:EnableMouse(true)

    -- Embedded Rides sits directly below the flush Xius Core shell header (30px).
    -- Standalone Rides owns its own flush 30px header and outer border.
    local topAnchor
    if isStandalone then
        panel:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, 0)
        panel:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", 0, 0)
        F.ApplyOuterChrome(parent)
        local headerBar = CreateFrame("Frame", nil, panel)
        headerBar:SetHeight(HEADER_H)
        headerBar:SetPoint("TOPLEFT", panel, "TOPLEFT", 1, -1)
        headerBar:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -1, -1)
        local headerFill = headerBar:CreateTexture(nil, "BACKGROUND")
        headerFill:SetAllPoints()
        headerFill:SetColorTexture(0.075, 0.064, 0.055, 0.98)
        local headerRule = headerBar:CreateTexture(nil, "BORDER")
        headerRule:SetHeight(1)
        headerRule:SetPoint("BOTTOMLEFT")
        headerRule:SetPoint("BOTTOMRIGHT")
        headerRule:SetColorTexture(0.29, 0.29, 0.31, 0.85)
        local titleFS = Style.Label(headerBar, "Xius LFG · Rides", "XiusLFGHeadingFont")
        titleFS:SetPoint("LEFT", headerBar, "LEFT", 12, 0)
        titleFS:SetTextColor(BADGE.GOLD[1], BADGE.GOLD[2], BADGE.GOLD[3])
        local closeBtn = Style.CreateCloseButton(headerBar)
        closeBtn:SetPoint("RIGHT", headerBar, "RIGHT", -4, 0)
        closeBtn:SetScript("OnClick", function()
            if parent and parent.Hide then
                parent:Hide()
            end
        end)
        topAnchor = headerBar
    else
        local shellH = (ns.Shell and ns.Shell.HEADER_H) or 0
        panel:SetPoint("TOPLEFT", parent, "TOPLEFT", 3, -(shellH + 3))
        panel:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", -3, 3)
        local baseLevel = (parent and parent.GetFrameLevel and parent:GetFrameLevel()) or 1
        if not Wire.Hidden(baseLevel) and type(baseLevel) == "number" then
            panel:SetFrameLevel(max(1, baseLevel + 10))
        end
        local bg = panel:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints()
        bg:SetColorTexture(C.window[1], C.window[2], C.window[3], C.window[4] or 1)
    end
    panel:Hide()

    -- Top Filter Toolbar (Browse subFilter chrome)
    local toolbar = CreateFrame("Frame", nil, panel)
    toolbar:SetHeight(TOOLBAR_H)
    if topAnchor then
        toolbar:SetPoint("TOPLEFT", topAnchor, "BOTTOMLEFT", 0, 0)
        toolbar:SetPoint("TOPRIGHT", topAnchor, "BOTTOMRIGHT", 0, 0)
    else
        toolbar:SetPoint("TOPLEFT", panel, "TOPLEFT", 0, 0)
        toolbar:SetPoint("TOPRIGHT", panel, "TOPRIGHT", 0, 0)
    end
    local tbFill = toolbar:CreateTexture(nil, "BACKGROUND")
    tbFill:SetAllPoints()
    tbFill:SetColorTexture(unpack(C.subFilterBg))
    local tbRule = toolbar:CreateTexture(nil, "BORDER")
    tbRule:SetHeight(1)
    tbRule:SetPoint("BOTTOMLEFT")
    tbRule:SetPoint("BOTTOMRIGHT")
    tbRule:SetColorTexture(unpack(C.subFilterRule))

    local filterBtn, filterLbl = Style.CreateDarkButton(toolbar, F.FilterLabel(Model.NormalizeFilter()), "XiusLFGTextFont")
    filterBtn:SetSize(184, 26)
    filterBtn:SetPoint("LEFT", toolbar, "LEFT", 10, 0)
    filterLbl:ClearAllPoints()
    filterLbl:SetPoint("LEFT", filterBtn, "LEFT", 8, 0)
    filterLbl:SetPoint("RIGHT", filterBtn, "RIGHT", -22, 0)
    filterLbl:SetJustifyH("LEFT")
    local chev = filterBtn:CreateTexture(nil, "ARTWORK")
    chev:SetSize(14, 14)
    chev:SetPoint("RIGHT", filterBtn, "RIGHT", -5, 0)
    chev:SetTexture("Interface\\ChatFrame\\UI-ChatIcon-ScrollDown-Up")
    filterBtn:SetScript("OnClick", function(self)
        F.OpenFilterDropdown(self, function()
            panel:Refresh()
        end)
    end)
    panel.filterBtn = filterBtn
    panel.filterLbl = filterLbl

    local closeOffset = (not isStandalone and ns.Shell and ns.Shell.CLOSE_RESERVE) or 0
    local refreshBtn = Style.CreateDarkButton(toolbar, "Refresh", "XiusLFGTextFont")
    refreshBtn:SetSize(86, 26)
    refreshBtn:SetPoint("RIGHT", toolbar, "RIGHT", -(10 + closeOffset), 0)
    refreshBtn:SetScript("OnClick", function()
        if Rides.Refresh then
            Rides.Refresh()
        end
        panel:Refresh()
    end)
    panel.refreshBtn = refreshBtn

    local findBtn = Style.CreateBurgundyButton(toolbar, "Find Drivers", "XiusLFGHeadingFont")
    findBtn:SetSize(112, 26)
    findBtn:SetPoint("RIGHT", refreshBtn, "LEFT", -8, 0)
    findBtn:SetScript("OnClick", function()
        Rides.Discover()
        panel:Refresh()
    end)

    local trustBtn, trustLbl = Style.CreateDarkButton(toolbar, "All", "XiusLFGTextFont")
    trustBtn:SetSize(96, 26)
    trustBtn:SetPoint("LEFT", filterBtn, "RIGHT", 6, 0)
    F.SetTooltip(trustBtn, "Driver Filter", "Shows all drivers by default. Click to toggle Trusted Only (Friends, Guild, and Recent Groupmates).")
    trustBtn:SetScript("OnClick", function()
        Model.SetTrustedOnly(not Model.trustedOnly)
        panel:Refresh()
    end)
    panel.trustBtn = trustBtn
    panel.trustLbl = trustLbl

    local searchBox, searchEB = F.MakeInput(toolbar, 26, "Filter driver or destination...")
    searchBox:SetPoint("LEFT", trustBtn, "RIGHT", 6, 0)
    searchBox:SetPoint("RIGHT", findBtn, "LEFT", -8, 0)
    searchEB:SetScript("OnTextChanged", function(self, userInput)
        searchBox.placeholder:SetShown((self:GetText() or "") == "")
        if userInput then
            Model.SetSearch(self:GetText())
            panel:Refresh()
        end
    end)
    panel.searchBox = searchBox

    -- Bottom Footer Bar (matches Xius Core flat footer)
    local footer = CreateFrame("Frame", nil, panel)
    footer:SetHeight(FOOTER_H)
    footer:SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", 0, 0)
    footer:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", 0, 0)
    local footerBg = footer:CreateTexture(nil, "BACKGROUND")
    footerBg:SetAllPoints()
    footerBg:SetColorTexture(unpack(C.footerBg))
    local footerRule = footer:CreateTexture(nil, "BORDER")
    footerRule:SetHeight(1)
    footerRule:SetPoint("TOPLEFT", footer, "TOPLEFT", 8, 0)
    footerRule:SetPoint("TOPRIGHT", footer, "TOPRIGHT", -8, 0)
    footerRule:SetColorTexture(unpack(C.footerRule))

    local settingsBtn = Style.CreateDarkButton(footer, "Settings", "GameFontNormal")
    settingsBtn:SetSize(90, 28)
    settingsBtn:SetPoint("RIGHT", footer, "RIGHT", -10, 0)
    settingsBtn:SetScript("OnClick", F.OpenSettings)
    panel.settingsBtn = settingsBtn

    local footerFS = Style.Label(footer, "", "XiusLFGTextFont")
    footerFS:SetPoint("LEFT", footer, "LEFT", 12, 0)
    footerFS:SetPoint("RIGHT", settingsBtn, "LEFT", -10, 0)
    footerFS:SetJustifyH("LEFT")
    footerFS:SetWordWrap(false)
    panel.footerFS = footerFS

    -- Two-Pane Content Body (matches Browse.lua PANE_GAP = 10)
    local body = CreateFrame("Frame", nil, panel)
    body:SetPoint("TOPLEFT", toolbar, "BOTTOMLEFT", 8, -8)
    body:SetPoint("BOTTOMRIGHT", footer, "TOPRIGHT", -8, 8)
    panel.body = body

    local leftPane = F.MakePaneFrame(body, "Open Drivers (0)")
    local rightPane = F.MakePaneFrame(body, "Request & Drive")
    panel.leftPane = leftPane
    panel.rightPane = rightPane

    F.BuildLeftPane(panel, leftPane)
    F.BuildRightPane(panel, rightPane)

    function panel:LayoutPanes()
        local w = body:GetWidth()
        local h = body:GetHeight()
        if Wire.Hidden(w) or type(w) ~= "number" or w < 300 then
            w = DEFAULT_W - 28
        end
        if Wire.Hidden(h) or type(h) ~= "number" or h < 200 then
            h = DEFAULT_H - HEADER_H - TOOLBAR_H - FOOTER_H - 46
        end
        local paneW = floor((w - PANE_GAP) / 2)
        leftPane:ClearAllPoints()
        leftPane:SetPoint("TOPLEFT", body, "TOPLEFT", 0, 0)
        leftPane:SetSize(paneW, h)

        rightPane:ClearAllPoints()
        rightPane:SetPoint("TOPLEFT", leftPane, "TOPRIGHT", PANE_GAP, 0)
        rightPane:SetSize(w - paneW - PANE_GAP, h)

        local locW = max(200, paneW - 20)
        if panel.svcButtons then
            local svcCount = #panel.svcButtons
            local svcW = floor((locW - ((svcCount - 1) * 4)) / svcCount)
            for i = 1, svcCount do
                local btn = panel.svcButtons[i]
                btn:ClearAllPoints()
                btn:SetSize(svcW, 20)
                btn:SetPoint("LEFT", panel.svcBar, "LEFT", 10 + (i - 1) * (svcW + 4), 0)
            end
        end
        local pillW = floor((locW - 6) / 2)
        for i = 1, #panel.locButtons do
            local pill = panel.locButtons[i]
            local col = (i - 1) % 2
            local r = floor((i - 1) / 2)
            pill:ClearAllPoints()
            pill:SetSize(pillW, 22)
            pill:SetPoint("TOPLEFT", panel.locHost, "TOPLEFT", col * (pillW + 6), -(r * 26))
        end

        local contentW = max(180, paneW - SCROLL_RESERVE - 6)
        panel.scrollContent:SetWidth(contentW)
    end

    function panel:RenderDrivers()
        local entries = panel._entries or {}
        local total = #entries
        panel.leftPane.title:SetText("Open Drivers (" .. tostring(total) .. ")")
        panel.emptyFS:SetShown(total == 0)

        for i = 1, total do
            local entry = entries[i]
            local row = F.AcquireDriverRow(panel, i)
            row._entryKey = entry.key
            rowEntries[row] = entry
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", panel.scrollContent, "TOPLEFT", 0, -((i - 1) * DRIVER_ROW_H))
            row:SetPoint("TOPRIGHT", panel.scrollContent, "TOPRIGHT", 0, -((i - 1) * DRIVER_ROW_H))
            row.destFS:SetText(entry.destination)
            row.fareFS:SetText(entry.fare)
            row.peerFS:SetText(entry.peer)
            if entry.prefix == "WYFT" then
                F.PaintBox(row.badge, BADGE.WYFT_BG, BADGE.WYFT_TXT)
                row.badge.fs:SetText("WYFT")
                row.badge.fs:SetTextColor(BADGE.WYFT_TXT[1], BADGE.WYFT_TXT[2], BADGE.WYFT_TXT[3])
            else
                F.PaintBox(row.badge, BADGE.WUBER_BG, BADGE.WUBER_TXT)
                row.badge.fs:SetText("WUBER")
                row.badge.fs:SetTextColor(BADGE.WUBER_TXT[1], BADGE.WUBER_TXT[2], BADGE.WUBER_TXT[3])
            end
            local st = SERVICE_STYLES[entry.serviceType] or SERVICE_STYLES.SUMMON
            row.svcBadge:SetWidth(st.width)
            F.PaintBox(row.svcBadge, st.bg, st.txt)
            row.svcBadge.fs:SetText(st.text)
            row.svcBadge.fs:SetTextColor(st.txt[1], st.txt[2], st.txt[3])
            local ts = entry.trust and TRUST_STYLES[entry.trust]
            row.peerFS:ClearAllPoints()
            row.peerFS:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 10, 6)
            if ts then
                row.trustBg:SetColorTexture(unpack(ts.tint))
                row.trustBg:Show()
                row.trustBar:SetColorTexture(unpack(ts.txt))
                row.trustBar:Show()
                F.PaintBox(row.trustBadge, ts.bg, ts.txt)
                row.trustBadge.fs:SetText(entry.trustLabel or "")
                row.trustBadge.fs:SetTextColor(ts.txt[1], ts.txt[2], ts.txt[3])
                row.trustBadge:Show()
                row.peerFS:SetPoint("RIGHT", row.trustBadge, "LEFT", -6, 0)
            else
                row.trustBg:Hide()
                row.trustBar:Hide()
                row.trustBadge:Hide()
                row.peerFS:SetPoint("RIGHT", row.svcBadge, "LEFT", -6, 0)
            end
            local selected = (Model.selected == entry.key)
            row.selBg:SetShown(selected)
            row.marker:SetShown(selected)
            row:Show()
        end
        for i = total + 1, #panel.driverRows do
            panel.driverRows[i]._entryKey = nil
            rowEntries[panel.driverRows[i]] = nil
            panel.driverRows[i]:Hide()
        end
        panel.scroll:UpdateRange(max(1, total * DRIVER_ROW_H), false, false)
    end

    function panel:Refresh()
        Model.NormalizeFilter()
        panel.filterLbl:SetText(F.FilterLabel(Model.network))
        if Model.trustedOnly then
            panel.trustLbl:SetText("Trusted Only")
            panel.trustLbl:SetTextColor(BADGE.FRIEND_TXT[1], BADGE.FRIEND_TXT[2], BADGE.FRIEND_TXT[3])
            panel.trustBtn:SetBackdropBorderColor(BADGE.FRIEND_TXT[1], BADGE.FRIEND_TXT[2], BADGE.FRIEND_TXT[3], 1)
        else
            panel.trustLbl:SetText("All")
            panel.trustLbl:SetTextColor(unpack(C.goldButtonText))
            panel.trustBtn:SetBackdropBorderColor(unpack(C.panelBorder))
        end
        if panel.svcButtons then
            for i = 1, #panel.svcButtons do
                local btn = panel.svcButtons[i]
                local active = (Model.service == btn._serviceValue)
                if active then
                    btn:SetBackdropBorderColor(BADGE.GOLD[1], BADGE.GOLD[2], BADGE.GOLD[3], 1)
                    btn.label:SetTextColor(BADGE.GOLD[1], BADGE.GOLD[2], BADGE.GOLD[3])
                else
                    btn:SetBackdropBorderColor(unpack(C.panelBorder))
                    btn.label:SetTextColor(unpack(C.goldButtonText))
                end
            end
        end
        panel.searchBox:SetValue(Model.search)
        panel.clearLocBtn:SetShown((Model.search or "") ~= "")

        local searchLower = (Model.search or ""):lower()
        for i = 1, #panel.locButtons do
            local pill = panel.locButtons[i]
            local active = searchLower ~= "" and pill._locName:lower() == searchLower
            if active then
                pill:SetBackdropBorderColor(BADGE.GOLD[1], BADGE.GOLD[2], BADGE.GOLD[3], 1)
                pill.label:SetTextColor(BADGE.GOLD[1], BADGE.GOLD[2], BADGE.GOLD[3])
            else
                pill:SetBackdropBorderColor(unpack(C.panelBorder))
                pill.label:SetTextColor(unpack(C.goldButtonText))
            end
        end

        panel._entries = Model.List()
        panel:LayoutPanes()
        panel:RenderDrivers()

        local reqSvc = Rides.Form.serviceType or "SUMMON"
        local isEatsReq = (reqSvc == "EATS")
        if panel.reqModeBtns then
            for i = 1, #panel.reqModeBtns do
                local b = panel.reqModeBtns[i]
                local on = (b._modeValue == reqSvc)
                if on then
                    b:SetBackdropBorderColor(BADGE.GOLD[1], BADGE.GOLD[2], BADGE.GOLD[3], 1)
                    b.label:SetTextColor(BADGE.GOLD[1], BADGE.GOLD[2], BADGE.GOLD[3])
                else
                    b:SetBackdropBorderColor(unpack(C.panelBorder))
                    b.label:SetTextColor(unpack(C.goldButtonText))
                end
            end
        end
        panel.reqHead:SetText(isEatsReq and "Food & Water Order" or (reqSvc == "PORTAL" and "Portal Request" or "Custom Ride Request"))
        panel.peerRow.label:SetText(isEatsReq and "Mage" or "Driver")
        panel.destRow:SetShown(not isEatsReq)
        panel.fareRow:SetShown(not isEatsReq)
        panel.offerRow:SetShown(not isEatsReq)
        panel.eatsWaterRow:SetShown(isEatsReq)
        panel.eatsFoodRow:SetShown(isEatsReq)
        panel.eatsFeeRow:SetShown(isEatsReq)
        if reqSvc == "PORTAL" then
            panel.destBox.placeholder:SetText("Portal city (e.g. Stormwind)...")
        else
            panel.destBox.placeholder:SetText("Destination (e.g. Stormwind)...")
        end
        panel.sendBtnLbl:SetText(isEatsReq and "Place Order" or "Send Request")

        local wRank = Wire.Number(Rides.Form.eatsWaterRank, 7) or 7
        local fRank = Wire.Number(Rides.Form.eatsFoodRank, 7) or 7
        local wStacks = Wire.Number(Rides.Form.eatsWaterStacks, 6) or 0
        local fStacks = Wire.Number(Rides.Form.eatsFoodStacks, 6) or 0
        panel.eatsWaterRow.rankLbl:SetText("Rank " .. tostring(wRank))
        panel.eatsWaterRow.stacksFS:SetText(tostring(wStacks) .. (wStacks == 1 and " stack" or " stacks"))
        panel.eatsFoodRow.rankLbl:SetText("Rank " .. tostring(fRank))
        panel.eatsFoodRow.stacksFS:SetText(tostring(fStacks) .. (fStacks == 1 and " stack" or " stacks"))

        panel.peerBox:SetValue(Rides.Form.peer)
        panel.destBox:SetValue(Rides.Form.destination)
        panel.fareBox:SetValue(Rides.Form.fare)
        panel.offerBox:SetValue(Rides.Form.offer)
        panel.eatsFeeBox:SetValue(Rides.Form.eatsFee or "50s")
        panel.reqNetLbl:SetText(F.NetworkLabel(Rides.Form.network))

        local drvSvc = Rides.Form.driverServiceType or "SUMMON"
        local isEatsDrv = (drvSvc == "EATS")
        if panel.drvModeBtns then
            for i = 1, #panel.drvModeBtns do
                local b = panel.drvModeBtns[i]
                local on = (b._modeValue == drvSvc)
                if on then
                    b:SetBackdropBorderColor(BADGE.GOLD[1], BADGE.GOLD[2], BADGE.GOLD[3], 1)
                    b.label:SetTextColor(BADGE.GOLD[1], BADGE.GOLD[2], BADGE.GOLD[3])
                else
                    b:SetBackdropBorderColor(unpack(C.panelBorder))
                    b.label:SetTextColor(unpack(C.goldButtonText))
                end
            end
        end
        panel.drvDestRow:SetShown(not isEatsDrv)
        panel.drvFareRow.label:SetText(isEatsDrv and "Delivery fee" or "Advertised fare")
        panel.drvDestBox:SetValue(Rides.Form.driverDestination)
        panel.drvFareBox:SetValue(Rides.Form.driverFare)

        local activeRide, activeDriver, activeEats, activeEatsProvider = Rides.State()
        if activeEats and (not activeRide or isEatsReq) then
            local fareTxt = Wire.FormatFare(activeEats.fare) or "?"
            panel.activeBar.statusFS:SetText(
                (Wire.Text(activeEats.peer) or "?") .. " · Food & Water (" .. tostring(activeEats.stacks or 0)
                .. "x) · " .. fareTxt .. " · " .. tostring(activeEats.state or "")
            )
            panel.activeBar.acceptBtnLbl:SetText("Got It")
            panel.activeBar.arrivedBtn:Hide()
            panel.activeBar:Show()
        elseif activeRide then
            local fareTxt = Wire.FormatFare(activeRide.fare) or "?"
            panel.activeBar.statusFS:SetText(
                (Wire.Text(activeRide.peer) or "?") .. " · " .. fareTxt .. " · " .. tostring(activeRide.state or "")
            )
            panel.activeBar.acceptBtnLbl:SetText("Accepted")
            panel.activeBar.arrivedBtn:Show()
            panel.activeBar:Show()
        else
            panel.activeBar:Hide()
        end

        if isEatsDrv then
            if activeEatsProvider then
                panel.drvStatusFS:SetText("Online · Food & Water · " .. Model.ActiveNetworksLabel())
                panel.drvStatusFS:SetTextColor(BADGE.ONLINE[1], BADGE.ONLINE[2], BADGE.ONLINE[3])
                panel.driveBtnLbl:SetText("Go Offline")
            else
                panel.drvStatusFS:SetText("Offline · Food & Water")
                panel.drvStatusFS:SetTextColor(BADGE.MUTED[1], BADGE.MUTED[2], BADGE.MUTED[3])
                panel.driveBtnLbl:SetText("Go Online")
            end
        elseif activeDriver then
            local modeLabel = (activeDriver.serviceType == "PORTAL") and "Portal" or "Summon"
            panel.drvStatusFS:SetText("Online · " .. modeLabel .. " · " .. Model.ActiveNetworksLabel())
            panel.drvStatusFS:SetTextColor(BADGE.ONLINE[1], BADGE.ONLINE[2], BADGE.ONLINE[3])
            panel.driveBtnLbl:SetText("Go Offline")
        else
            panel.drvStatusFS:SetText("Offline")
            panel.drvStatusFS:SetTextColor(BADGE.MUTED[1], BADGE.MUTED[2], BADGE.MUTED[3])
            panel.driveBtnLbl:SetText("Go Online")
        end

        local summary = Model.Summary()
        local statusTxt = Wire.Text(Rides.status)
        if statusTxt and statusTxt ~= "" then
            panel.footerFS:SetText(summary .. "  |cffFFD100· " .. statusTxt .. "|r")
        else
            panel.footerFS:SetText(summary)
        end
    end

    panel:SetScript("OnShow", function(self)
        if Rides.RefreshTrust then
            Rides.RefreshTrust()
        end
        F.ApplyPanelTheme(self)
        self:LayoutPanes()
        self:Refresh()
    end)
    panel:SetScript("OnHide", F.CloseDropdown)
    panel:SetScript("OnSizeChanged", function(self)
        if self:IsShown() then
            self:LayoutPanes()
            self:RenderDrivers()
        end
    end)

    activePanels[panel] = true
    F.ApplyPanelTheme(panel)
    Rides.Watch(panel)
    return panel
end

---------------------------------------------------------------------------
-- Standalone Pop-Out Window (Exact Same Wide 2-Pane Builder & Skinning)
---------------------------------------------------------------------------

function Rides.ToggleStandalone()
    if InCombatLockdown and InCombatLockdown() then
        return false
    end
    if not Rides.Settings().enabled then
        F.OpenSettings()
        return false
    end
    if not standaloneFrame then
        local win = Style.CreateSidePanel(UIParent, "XiusLFGRidesStandaloneFrame")
        win:SetSize(DEFAULT_W, DEFAULT_H)
        win:SetPoint("CENTER")
        win:SetFrameStrata("DIALOG")
        win:SetMovable(true)
        win:RegisterForDrag("LeftButton")
        win:SetScript("OnDragStart", win.StartMoving)
        win:SetScript("OnDragStop", win.StopMovingOrSizing)
        win:Hide()
        win.panel = Rides.BuildFinder(win, nil, true)
        win.panel:Show()
        if _G.UISpecialFrames then
            _G.UISpecialFrames[#_G.UISpecialFrames + 1] = "XiusLFGRidesStandaloneFrame"
        end
        standaloneFrame = win
    end
    if standaloneFrame:IsShown() then
        standaloneFrame:Hide()
    else
        standaloneFrame:Show()
        standaloneFrame.panel:Refresh()
    end
    return true
end
