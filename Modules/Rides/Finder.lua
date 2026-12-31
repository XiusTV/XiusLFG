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
    ONLINE = { 0.25, 0.90, 0.35, 1 },
    GOLD = { 1, 209 / 255, 0, 1 },
    MUTED = { 0.50, 0.50, 0.50, 1 },
}

local F = {}
local activePanels = setmetatable({}, { __mode = "k" })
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

function F.ApplyPanelTheme(panel)
    if not panel then
        return
    end
    local classic = F.IsClassicTheme()
    local border = classic and C.panelBorder or { 0.29, 0.29, 0.31, 0.95 }
    local paneBorder = classic and C.paneBorder or { 0.29, 0.29, 0.31, 0.90 }
    if panel._isStandalone and panel._hostFrame then
        local Lib = F.SettingsLib()
        if Lib and Lib.ApplyFrameTheme then
            pcall(Lib.ApplyFrameTheme, Lib, panel._hostFrame, "panel", {
                darkBg = true,
                alpha = 0.96,
            })
            panel._appliedCoreTheme = true
        elseif panel._hostFrame.SetBackdropBorderColor then
            panel._hostFrame:SetBackdropBorderColor(unpack(border))
        end
    end
    if panel.SetBackdropBorderColor then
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

    local box, eb = F.MakeInput(row, 24, placeholder)
    box:SetPoint("LEFT", lbl, "RIGHT", 8, 0)
    box:SetPoint("RIGHT", row, "RIGHT", 0, 0)

    if tooltipText then
        F.SetTooltip(eb, labelText, tooltipText)
        F.SetTooltip(box, labelText, tooltipText)
    end
    return box, eb, row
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

    -- Default Locations sub-bar (cleanly unclipped 2-column chip grid)
    local locSection = CreateFrame("Frame", nil, leftPane)
    locSection:SetPoint("TOPLEFT", leftPane.header, "BOTTOMLEFT", 0, 0)
    locSection:SetPoint("TOPRIGHT", leftPane.header, "BOTTOMRIGHT", 0, 0)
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

    local selBg = row:CreateTexture(nil, "BACKGROUND")
    selBg:SetAllPoints()
    selBg:SetColorTexture(unpack(C.rowSelected))
    selBg:Hide()
    row.selBg = selBg

    local marker = row:CreateTexture(nil, "ARTWORK")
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
    peerFS:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", -76, 6)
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

    row:SetScript("OnClick", function(self)
        if self._entryKey and Model.SelectDriver(self._entryKey) then
            panel:Refresh()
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

    local peerBox, peerEB = F.MakeFormRow(host, -26, "Driver", "Driver whisper name...",
        "Enter the driver's full whisper name, or click a driver row on the left.")
    peerEB:SetScript("OnTextChanged", function(self, userInput)
        peerBox.placeholder:SetShown((self:GetText() or "") == "")
        if userInput then
            Rides.Form.peer = Wire.Text(self:GetText()) or ""
        end
    end)
    panel.peerBox = peerBox

    local destBox, destEB = F.MakeFormRow(host, -54, "Destination", "Destination (e.g. Stormwind)...",
        "Use the destination advertised by the driver, or click a Default Location on the left.")
    destEB:SetScript("OnTextChanged", function(self, userInput)
        destBox.placeholder:SetShown((self:GetText() or "") == "")
        if userInput then
            Rides.Form.destination = Wire.Text(self:GetText()) or ""
        end
    end)
    panel.destBox = destBox

    local fareBox, fareEB = F.MakeFormRow(host, -82, "Maximum fare", "1g",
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

    local offerBox, offerEB = F.MakeFormRow(host, -110, "Optional offer", "Leave blank for requested fare...",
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

    local netRow = CreateFrame("Frame", nil, host)
    netRow:SetHeight(24)
    netRow:SetPoint("TOPLEFT", host, "TOPLEFT", 12, -138)
    netRow:SetPoint("TOPRIGHT", host, "TOPRIGHT", -12, -138)

    local netLbl = Style.Label(netRow, "Network", "XiusLFGTextFont")
    netLbl:SetPoint("LEFT", netRow, "LEFT", 0, 0)
    netLbl:SetWidth(124)
    netLbl:SetJustifyH("LEFT")
    netLbl:SetTextColor(0.88, 0.85, 0.78)

    local netBtn, netBtnLbl = Style.CreateDarkButton(netRow, F.NetworkLabel(Rides.Form.network), "XiusLFGTextFont")
    netBtn:SetHeight(24)
    netBtn:SetPoint("LEFT", netLbl, "RIGHT", 8, 0)
    netBtn:SetPoint("RIGHT", netRow, "RIGHT", 0, 0)
    F.SetTooltip(netBtn, "Target Network", "Matches the selected driver card automatically. Click to switch for custom requests.")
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

    local sendBtn = Style.CreateBurgundyButton(host, "Send Request", "XiusLFGHeadingFont")
    sendBtn:SetHeight(26)
    sendBtn:SetPoint("TOPLEFT", host, "TOPLEFT", 12, -166)
    sendBtn:SetPoint("TOPRIGHT", host, "TOPRIGHT", -12, -166)
    sendBtn:SetScript("OnClick", function()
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

    local activeBar = CreateFrame("Frame", nil, host, _G.BackdropTemplateMixin and "BackdropTemplate" or nil)
    activeBar:SetHeight(44)
    activeBar:SetPoint("TOPLEFT", sendBtn, "BOTTOMLEFT", 0, -6)
    activeBar:SetPoint("TOPRIGHT", sendBtn, "BOTTOMRIGHT", 0, -6)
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
        Rides.Cancel()
        panel:Refresh()
    end)
    local acceptBtn = Style.CreateDarkButton(activeBar, "Accepted", "GameFontNormalSmall")
    acceptBtn:SetSize(80, 18)
    acceptBtn:SetPoint("LEFT", cancelBtn, "RIGHT", 6, 0)
    acceptBtn:SetScript("OnClick", function()
        Rides.Acknowledge("Y")
        panel:Refresh()
    end)
    local arrivedBtn = Style.CreateDarkButton(activeBar, "Arrived", "GameFontNormalSmall")
    arrivedBtn:SetSize(72, 18)
    arrivedBtn:SetPoint("LEFT", acceptBtn, "RIGHT", 6, 0)
    arrivedBtn:SetScript("OnClick", function()
        Rides.Acknowledge("L")
        panel:Refresh()
    end)
    panel.activeBar = activeBar

    -- Horizontal divider between Request and Drive (fits cleanly inside 406px host height)
    local hDiv = host:CreateTexture(nil, "ARTWORK")
    hDiv:SetHeight(1)
    hDiv:SetPoint("TOPLEFT", host, "TOPLEFT", 12, -248)
    hDiv:SetPoint("TOPRIGHT", host, "TOPRIGHT", -12, -248)
    hDiv:SetColorTexture(unpack(C.headerRule))

    local driveHead = Style.Label(host, "Drive", "XiusLFGListingHeadingFont")
    driveHead:SetPoint("TOPLEFT", hDiv, "BOTTOMLEFT", 0, -8)
    driveHead:SetTextColor(BADGE.GOLD[1], BADGE.GOLD[2], BADGE.GOLD[3])

    local drvDestBox, drvDestEB = F.MakeFormRow(host, -274, "Advertised dest", "Destination to advertise...",
        "The destination displayed to riders on your enabled networks.")
    drvDestEB:SetScript("OnTextChanged", function(self, userInput)
        drvDestBox.placeholder:SetShown((self:GetText() or "") == "")
        if userInput then
            Rides.Form.driverDestination = Wire.Text(self:GetText()) or ""
        end
    end)
    panel.drvDestBox = drvDestBox

    local drvFareBox, drvFareEB = F.MakeFormRow(host, -302, "Advertised fare", "1g",
        "Example: 2g5s10c. Wyft accepts 0c; stock Wuber hides fares below 1g (50s wire floor).")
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

    local drvStatusFS = Style.Label(host, "Offline", "XiusLFGTextFont")
    drvStatusFS:SetPoint("TOPLEFT", host, "TOPLEFT", 12, -332)
    drvStatusFS:SetPoint("TOPRIGHT", host, "TOPRIGHT", -12, -332)
    drvStatusFS:SetJustifyH("LEFT")
    drvStatusFS:SetWordWrap(false)
    panel.drvStatusFS = drvStatusFS

    local driveBtn, driveBtnLbl = Style.CreateWarmButton(host, "Go Online", "XiusLFGHeadingFont")
    driveBtn:SetHeight(26)
    driveBtn:SetPoint("TOPLEFT", host, "TOPLEFT", 12, -350)
    driveBtn:SetPoint("TOPRIGHT", host, "TOPRIGHT", -12, -350)
    driveBtn:SetScript("OnClick", function()
        local _, activeDriver = Rides.State()
        if activeDriver then
            Rides.Close()
        else
            F.ParseAndFormatFare(drvFareBox, "driverFare", false)
            if Rides.InvalidFare.driverFare then
                panel:Refresh()
                return
            end
            if not Rides.Open(Rides.Form.driverDestination, Wire.ParseFare(Rides.Form.driverFare)) then
                Rides.status = "Enter a destination and a valid fare."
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

    if isStandalone then
        panel:SetPoint("TOPLEFT", parent, "TOPLEFT", 4, -4)
        panel:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", -4, 4)
    else
        panel:SetPoint("TOPLEFT", parent, "TOPLEFT", 6, -24)
        panel:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", -6, 6)
    end
    F.PaintBox(panel, C.window, C.panelBorder)
    panel:Hide()

    -- Top Header Bar (Browse gradient + centered gold title clear of portrait)
    local headerBar = CreateFrame("Frame", nil, panel)
    headerBar:SetHeight(HEADER_H)
    headerBar:SetPoint("TOPLEFT", panel, "TOPLEFT", 1, -1)
    headerBar:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -1, -1)
    local headerFill = headerBar:CreateTexture(nil, "BACKGROUND")
    headerFill:SetAllPoints()
    Style.SetGradient(headerFill, "VERTICAL",
        C.headerBottom[1], C.headerBottom[2], C.headerBottom[3], 1,
        C.headerTop[1], C.headerTop[2], C.headerTop[3], 1)
    local headerRule = headerBar:CreateTexture(nil, "BORDER")
    headerRule:SetHeight(1)
    headerRule:SetPoint("BOTTOMLEFT")
    headerRule:SetPoint("BOTTOMRIGHT")
    headerRule:SetColorTexture(unpack(C.headerRule))

    local titleFS = Style.Label(headerBar, "Rides", "XiusLFGHeadingFont")
    titleFS:SetPoint("CENTER", headerBar, "CENTER", 0, 0)
    titleFS:SetTextColor(BADGE.GOLD[1], BADGE.GOLD[2], BADGE.GOLD[3])

    if isStandalone then
        local closeBtn = Style.CreateCloseButton(headerBar)
        closeBtn:SetPoint("RIGHT", headerBar, "RIGHT", -4, 0)
        closeBtn:SetScript("OnClick", function()
            if parent and parent.Hide then
                parent:Hide()
            end
        end)
    end

    -- Top Filter Toolbar (Browse subFilter chrome)
    local toolbar = CreateFrame("Frame", nil, panel)
    toolbar:SetHeight(TOOLBAR_H)
    toolbar:SetPoint("TOPLEFT", headerBar, "BOTTOMLEFT", 0, 0)
    toolbar:SetPoint("TOPRIGHT", headerBar, "BOTTOMRIGHT", 0, 0)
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

    local refreshBtn = Style.CreateDarkButton(toolbar, "Refresh", "XiusLFGTextFont")
    refreshBtn:SetSize(86, 26)
    refreshBtn:SetPoint("RIGHT", toolbar, "RIGHT", -10, 0)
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

    local searchBox, searchEB = F.MakeInput(toolbar, 26, "Filter driver or destination...")
    searchBox:SetPoint("LEFT", filterBtn, "RIGHT", 8, 0)
    searchBox:SetPoint("RIGHT", findBtn, "LEFT", -8, 0)
    searchEB:SetScript("OnTextChanged", function(self, userInput)
        searchBox.placeholder:SetShown((self:GetText() or "") == "")
        if userInput then
            Model.SetSearch(self:GetText())
            panel:Refresh()
        end
    end)
    panel.searchBox = searchBox

    -- Bottom Footer Bar (matches Browse.lua FOOTER_H = 46)
    local footer = CreateFrame("Frame", nil, panel)
    footer:SetHeight(FOOTER_H)
    footer:SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", 1, 1)
    footer:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -1, 1)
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
            local selected = (Model.selected == entry.key)
            row.selBg:SetShown(selected)
            row.marker:SetShown(selected)
            row:Show()
        end
        for i = total + 1, #panel.driverRows do
            panel.driverRows[i]._entryKey = nil
            panel.driverRows[i]:Hide()
        end
        panel.scroll:UpdateRange(max(1, total * DRIVER_ROW_H), false, false)
    end

    function panel:Refresh()
        Model.NormalizeFilter()
        panel.filterLbl:SetText(F.FilterLabel(Model.network))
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

        panel.peerBox:SetValue(Rides.Form.peer)
        panel.destBox:SetValue(Rides.Form.destination)
        panel.fareBox:SetValue(Rides.Form.fare)
        panel.offerBox:SetValue(Rides.Form.offer)
        panel.reqNetLbl:SetText(F.NetworkLabel(Rides.Form.network))
        panel.drvDestBox:SetValue(Rides.Form.driverDestination)
        panel.drvFareBox:SetValue(Rides.Form.driverFare)

        local activeRide, activeDriver = Rides.State()
        if activeRide then
            local fareTxt = Wire.FormatFare(activeRide.fare) or "?"
            panel.activeBar.statusFS:SetText(
                (Wire.Text(activeRide.peer) or "?") .. " · " .. fareTxt .. " · " .. tostring(activeRide.state or "")
            )
            panel.activeBar:Show()
        else
            panel.activeBar:Hide()
        end

        if activeDriver then
            panel.drvStatusFS:SetText("Online · " .. Model.ActiveNetworksLabel())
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
