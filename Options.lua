--[[
    Xius LFG — Options (XiusCore settings integration).
]]

local addonName, ns = ...

local type = type
local pcall = pcall
local CreateFrame = CreateFrame
local UIParent = UIParent

local Const = ns.Const
local Fn = ns.Fn
local Options = ns.Options

local SUB_TABS = {
    { id = "lfg", text = "LFG" },
    { id = "chat", text = "Chat" },
    { id = "rides", text = "Rides" },
}

local ENABLE_ITEMS = {
    { value = true, text = "Enable" },
    { value = false, text = "Disable" },
}

local HIDE_MOD_ITEMS = {
    { value = "CTRL", text = "Ctrl + LMB" },
    { value = "ALT", text = "Alt + LMB" },
    { value = "NONE", text = "Disabled" },
}

local DETAILS_ITEMS = {
    { value = "full", text = "Info + chat" },
    { value = "info", text = "Info only" },
    { value = "hidden", text = "Hidden" },
}

local TOKEN_HELP = "Join request tokens: [level] [class] [role] [activity] [location]. Recruit tokens: [activity] [role] [groupsize]."

local fallbackFrame

local function DB()
    return Fn.OptionsDB()
end

local function SettingsLib()
    return _G.XiusCoreSettingsLib or _G.XiusUISettingsLib
end

local function CoreLoaded()
    if _G.XiusCore and _G.XiusCore.isCore then
        return true
    end
    if SettingsLib() then
        return true
    end
    if _G.C_AddOns and _G.C_AddOns.IsAddOnLoaded then
        local ok, loaded = pcall(_G.C_AddOns.IsAddOnLoaded, "XiusCore")
        if ok and loaded then
            return true
        end
    end
    return false
end

local function Apply()
    Fn.ApplyLive()
    if ns.Details and ns.Details.ApplySettings then
        ns.Details.ApplySettings()
    end
end

local function RefreshPage(subTab)
    local Lib = SettingsLib()
    local function Go()
        if Lib and Lib.ShowPage and Lib.page == "LFG" and Lib.frame and Lib.frame:IsShown() then
            local spec = Lib.modules and Lib.modules["LFG"]
            local targetTab = subTab or (spec and spec.activeSubTab) or "features"
            local scroll = Lib.scroll
            local savedScroll = scroll and scroll.GetVerticalScroll and scroll:GetVerticalScroll() or nil
            if Lib.pageCache and Lib.pageCache["LFG"] then
                local stale = Lib.pageCache["LFG"]
                if stale.Hide then
                    stale:Hide()
                end
                if stale.SetParent then
                    stale:SetParent(nil)
                end
                Lib.pageCache["LFG"] = nil
            end
            Lib:ShowPage("LFG", targetTab)
            if savedScroll and scroll and scroll.SetVerticalScroll then
                local maxScroll = (scroll.GetVerticalScrollRange and scroll:GetVerticalScrollRange()) or savedScroll
                scroll:SetVerticalScroll(math.max(0, math.min(maxScroll, savedScroll)))
            end
        elseif Lib and Lib.RefreshPage then
            Lib:RefreshPage()
        end
    end
    if _G.C_Timer and _G.C_Timer.After then
        _G.C_Timer.After(0, Go)
    else
        Go()
    end
end

local function DetailsMode(db)
    if db.features and db.features.detailsPanel == false then
        return "hidden"
    end
    if db.detailsPanelInfoOnly then
        return "info"
    end
    return "full"
end

local function SetDetailsMode(db, value)
    if value == "hidden" then
        db.features.detailsPanel = false
        db.detailsPanelInfoOnly = false
    elseif value == "info" then
        db.features.detailsPanel = true
        db.detailsPanelInfoOnly = true
    else
        db.features.detailsPanel = true
        db.detailsPanelInfoOnly = false
    end
    Apply()
end

local function BuildFeaturesTab(api, db)
    api:AddSection("Group Finder")
    api:AddDropdown("Whispers list below Group Finder", ENABLE_ITEMS, function()
        return Fn.IsFeatureEnabled("whisperList")
    end, function(value)
        Fn.SetFeature("whisperList", value)
        Apply()
    end, "Shows an inbox pane for LFG-related whispers beside browse results.")

    api:AddDropdown("Hide listing shortcut", HIDE_MOD_ITEMS, function()
        return db.hideListingModifier or "CTRL"
    end, function(value)
        db.hideListingModifier = value
        Apply()
    end, "Modifier plus left-click on a listing to hide it for this session.")

    api:AddDropdown("Chat and group details panel", DETAILS_ITEMS, function()
        return DetailsMode(db)
    end, function(value)
        SetDetailsMode(db, value)
    end, "Side panel roster and listing note; full mode includes whisper chat.")

    api:AddDropdown("Send custom whisper with invite", ENABLE_ITEMS, function()
        return Fn.IsFeatureEnabled("inviteWhisper")
    end, function(value)
        Fn.SetFeature("inviteWhisper", value)
        Apply()
    end, "Sends the recruit template when you invite a solo player from browse.")

    api:AddSection("Layout")
    api:AddCheckbox("Detach chat from main window", function()
        return db.keepDetailsOpen and true or false
    end, function(value)
        db.keepDetailsOpen = value and true or false
        if ns.Details and ns.Details.SetDetached then
            ns.Details.SetDetached(db.keepDetailsOpen)
        end
        Apply()
    end, "Parents the details panel to the screen so it stays open while resizing the finder.")

    api:AddSection("Actions")
    api:AddButtonGroup({
        gap = 6,
        buttons = {
            {
                text = "Reset window size",
                width = 130,
                onClick = function()
                    Fn.ResetWindowSize()
                    RefreshPage()
                end,
            },
        },
    })
end

local function CleanTemplateText(text)
    return (tostring(text or ""):gsub("[\r\n]+", " "):match("^%s*(.-)%s*$")) or ""
end

local function AddTemplateBox(api, label, tip, get, set)
    if type(api.Gap) ~= "function" then
        return api:AddEditBox(label, get, set, tip)
    end
    local row = api:Gap(122)
    row.searchText = string.lower((label or "") .. " " .. (tip or "") .. " " .. (row.subTabTitle or ""))

    local title = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    title:SetPoint("TOPLEFT", row, "TOPLEFT", 16, -6)
    title:SetPoint("TOPRIGHT", row, "TOPRIGHT", -16, -6)
    title:SetJustifyH("LEFT")
    title:SetTextColor(0.92, 0.92, 0.94)
    title:SetText(label or "")

    local desc = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    desc:SetPoint("TOPLEFT", row, "TOPLEFT", 16, -24)
    desc:SetPoint("TOPRIGHT", row, "TOPRIGHT", -16, -24)
    desc:SetJustifyH("LEFT")
    desc:SetTextColor(0.62, 0.64, 0.68)
    desc:SetText(tip or "")

    local boxFrame = CreateFrame("Frame", nil, row)
    boxFrame:SetPoint("TOPLEFT", row, "TOPLEFT", 16, -42)
    boxFrame:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", -24, 12)
    boxFrame:EnableMouse(true)

    local border = boxFrame:CreateTexture(nil, "BACKGROUND")
    border:SetAllPoints()
    border:SetColorTexture(0.44, 0.33, 0.21, 1)

    local fill = boxFrame:CreateTexture(nil, "BORDER")
    fill:SetPoint("TOPLEFT", 1, -1)
    fill:SetPoint("BOTTOMRIGHT", -1, 1)
    fill:SetColorTexture(0.032, 0.025, 0.020, 1)

    local scroll = CreateFrame("ScrollFrame", nil, boxFrame)
    scroll:SetPoint("TOPLEFT", 8, -6)
    scroll:SetPoint("BOTTOMRIGHT", -8, 6)
    scroll:SetClipsChildren(true)
    scroll:EnableMouseWheel(true)

    local edit = CreateFrame("EditBox", nil, scroll)
    edit:SetSize(320, 48)
    edit:SetPoint("TOPLEFT")
    edit:SetFontObject(_G.GameFontHighlight)
    edit:SetTextColor(0.95, 0.93, 0.88)
    edit:SetMultiLine(true)
    edit:SetAutoFocus(false)
    edit:SetMaxLetters(255)
    edit:SetText(get and get() or "")
    scroll:SetScrollChild(edit)

    local function SyncWidth()
        local w = scroll:GetWidth()
        if w and w > 0 then
            edit:SetWidth(math.max(80, w))
        end
    end
    scroll:SetScript("OnSizeChanged", SyncWidth)
    scroll:SetScript("OnShow", SyncWidth)
    scroll:SetScript("OnMouseWheel", function(self, delta)
        local maxScroll = math.max(0, self:GetVerticalScrollRange() or 0)
        local cur = self:GetVerticalScroll() or 0
        self:SetVerticalScroll(math.max(0, math.min(maxScroll, cur - delta * 18)))
    end)

    boxFrame:SetScript("OnMouseDown", function(_, btn)
        if btn == "LeftButton" and edit:IsEnabled() then
            edit:SetFocus()
            edit:SetCursorPosition(#(edit:GetText() or ""))
        end
    end)

    edit:SetScript("OnEditFocusGained", function()
        border:SetColorTexture(0.85, 0.68, 0.32, 1)
    end)
    edit:SetScript("OnEditFocusLost", function(self)
        border:SetColorTexture(0.44, 0.33, 0.21, 1)
        local clean = CleanTemplateText(self:GetText())
        if clean ~= (self:GetText() or "") then
            self:SetText(clean)
        end
        if set then
            set(clean)
        end
    end)
    edit:SetScript("OnEnterPressed", function(self)
        local clean = CleanTemplateText(self:GetText())
        self:SetText(clean)
        if set then
            set(clean)
        end
        self:ClearFocus()
    end)
    edit:SetScript("OnEscapePressed", function(self)
        self:SetText(get and get() or "")
        self:ClearFocus()
    end)

    local div = row:CreateTexture(nil, "ARTWORK")
    div:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 16, 1)
    div:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", -16, 1)
    div:SetHeight(1)
    div:SetColorTexture(0.35, 0.28, 0.16, 0.35)

    function row:Refresh()
        if not edit:HasFocus() then
            edit:SetText(get and get() or "")
        end
    end

    return row
end

local function CreateInputBox(parent, width, height, maxLetters, placeholder)
    local boxFrame = CreateFrame("Frame", nil, parent)
    boxFrame:SetSize(width, height)
    boxFrame:EnableMouse(true)

    local border = boxFrame:CreateTexture(nil, "BACKGROUND")
    border:SetAllPoints()
    border:SetColorTexture(0.44, 0.33, 0.21, 1)

    local fill = boxFrame:CreateTexture(nil, "BORDER")
    fill:SetPoint("TOPLEFT", 1, -1)
    fill:SetPoint("BOTTOMRIGHT", -1, 1)
    fill:SetColorTexture(0.032, 0.025, 0.020, 1)

    local edit = CreateFrame("EditBox", nil, boxFrame)
    edit:SetPoint("TOPLEFT", 6, -2)
    edit:SetPoint("BOTTOMRIGHT", -6, 2)
    edit:SetFontObject(_G.GameFontHighlightSmall)
    edit:SetTextColor(0.95, 0.93, 0.88)
    edit:SetAutoFocus(false)
    edit:SetMaxLetters(maxLetters or 80)

    local hint = boxFrame:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    hint:SetPoint("LEFT", 7, 0)
    hint:SetPoint("RIGHT", -6, 0)
    hint:SetJustifyH("LEFT")
    hint:SetText(placeholder or "")

    local function SyncHint()
        hint:SetShown((edit:GetText() or "") == "" and not edit:HasFocus())
    end
    edit:SetScript("OnTextChanged", SyncHint)
    edit:SetScript("OnEditFocusGained", function()
        border:SetColorTexture(0.85, 0.68, 0.32, 1)
        SyncHint()
    end)
    edit:SetScript("OnEditFocusLost", function()
        border:SetColorTexture(0.44, 0.33, 0.21, 1)
        SyncHint()
    end)
    edit:SetScript("OnEscapePressed", function(self)
        self:ClearFocus()
    end)
    boxFrame:SetScript("OnMouseDown", function(_, btn)
        if btn == "LeftButton" then
            edit:SetFocus()
        end
    end)
    SyncHint()
    return boxFrame, edit
end

local function AddGuildIgnoreControls(api)
    local GuildIgnore = ns.GuildIgnore
    if not GuildIgnore
        or type(GuildIgnore.Add) ~= "function"
        or type(GuildIgnore.Remove) ~= "function"
        or type(GuildIgnore.List) ~= "function"
        or type(api.Gap) ~= "function" then
        api:AddNote("Guild blacklist unavailable. Restart WoW to finish loading.")
        return
    end
    local addRow = api:Gap(42)
    addRow.searchText = "guild ignore blacklist add reason"

    local guildBox, guildEdit = CreateInputBox(addRow, 150, 24, 48, "Guild name")
    guildBox:SetPoint("LEFT", addRow, "LEFT", 16, 0)

    local reasonBox, reasonEdit = CreateInputBox(addRow, 210, 24, 140, "Blacklist reason")
    reasonBox:SetPoint("LEFT", guildBox, "RIGHT", 8, 0)

    local addBtn = ns.Style and ns.Style.CreateBurgundyButton
        and ns.Style.CreateBurgundyButton(addRow, "Add")
        or CreateFrame("Button", nil, addRow, "UIPanelButtonTemplate")
    addBtn:SetSize(60, 24)
    addBtn:SetPoint("RIGHT", addRow, "RIGHT", -16, 0)
    if not (ns.Style and ns.Style.CreateBurgundyButton) then
        addBtn:SetText("Add")
    end

    local function SyncWidths()
        local w = addRow:GetWidth()
        if not w or w <= 0 then
            return
        end
        local avail = math.max(160, w - 32 - 60 - 16)
        local gw = math.max(100, math.min(180, math.floor(avail * 0.38)))
        guildBox:SetWidth(gw)
        reasonBox:SetWidth(math.max(80, avail - gw))
    end
    addRow:SetScript("OnSizeChanged", SyncWidths)
    addRow:SetScript("OnShow", SyncWidths)
    SyncWidths()

    local function Submit()
        local ok, result = GuildIgnore.Add(guildEdit:GetText(), reasonEdit:GetText())
        if not ok then
            Fn.Print(result or "Enter a guild name.")
            return
        end
        guildEdit:SetText("")
        reasonEdit:SetText("")
        guildEdit:ClearFocus()
        reasonEdit:ClearFocus()
        RefreshPage("lfg")
    end

    guildEdit:SetScript("OnEnterPressed", function()
        reasonEdit:SetFocus()
    end)
    reasonEdit:SetScript("OnEnterPressed", Submit)
    addBtn:SetScript("OnClick", Submit)

    local div = addRow:CreateTexture(nil, "ARTWORK")
    div:SetPoint("BOTTOMLEFT", addRow, "BOTTOMLEFT", 16, 1)
    div:SetPoint("BOTTOMRIGHT", addRow, "BOTTOMRIGHT", -16, 1)
    div:SetHeight(1)
    div:SetColorTexture(0.35, 0.28, 0.16, 0.35)

    local entries = GuildIgnore.List()
    if #entries == 0 then
        api:AddNote("No blacklisted guilds.")
        return
    end
    for _, rec in ipairs(entries) do
        local row = api:Gap(28)
        row.searchText = string.lower("guild blacklist ignore " .. rec.name .. " " .. (rec.reason or ""))

        local nameText = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        nameText:SetPoint("LEFT", row, "LEFT", 16, 0)
        nameText:SetWidth(150)
        nameText:SetJustifyH("LEFT")
        nameText:SetWordWrap(false)
        nameText:SetText("<" .. rec.name .. ">")

        local reasonText = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        reasonText:SetPoint("LEFT", nameText, "RIGHT", 8, 0)
        reasonText:SetPoint("RIGHT", row, "RIGHT", -88, 0)
        reasonText:SetJustifyH("LEFT")
        reasonText:SetWordWrap(false)
        if rec.reason ~= "" then
            reasonText:SetTextColor(0.86, 0.84, 0.78)
            reasonText:SetText(rec.reason)
        else
            reasonText:SetTextColor(0.60, 0.58, 0.54)
            reasonText:SetText(Const.DEFAULT_BLACKLIST_REASON)
        end

        local removeBtn = ns.Style and ns.Style.CreateDarkButton
            and ns.Style.CreateDarkButton(row, "Remove", "GameFontNormalSmall")
            or CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
        removeBtn:SetSize(64, 20)
        removeBtn:SetPoint("RIGHT", row, "RIGHT", -16, 0)
        if not (ns.Style and ns.Style.CreateDarkButton) then
            removeBtn:SetText("Remove")
        end
        local key = rec.key
        removeBtn:SetScript("OnClick", function()
            GuildIgnore.Remove(key)
            RefreshPage("lfg")
        end)

        local rdiv = row:CreateTexture(nil, "ARTWORK")
        rdiv:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 16, 1)
        rdiv:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", -16, 1)
        rdiv:SetHeight(1)
        rdiv:SetColorTexture(0.35, 0.28, 0.16, 0.22)
    end
end

local function BuildWhispersTab(api, db)
    api:AddNote(TOKEN_HELP)
    AddTemplateBox(
        api,
        "Invite / join request template",
        "Whisper sent to a group leader when you request to join.",
        function()
            return db.inviteTemplate or Const.DEFAULT_INVITE
        end,
        function(value)
            db.inviteTemplate = value
            Apply()
        end
    )

    AddTemplateBox(
        api,
        "Recruit template",
        "Optional whisper when inviting a player to your group.",
        function()
            return db.recruitTemplate or Const.DEFAULT_RECRUIT
        end,
        function(value)
            db.recruitTemplate = value
            Apply()
        end
    )

    api:AddSection("Guild Blacklist")
    api:AddCheckbox("Auto-reply when blacklisted guild requests invite", function()
        return Fn.IsFeatureEnabled("guildIgnoreReply")
    end, function(value)
        Fn.SetFeature("guildIgnoreReply", value)
        Apply()
    end)

    AddTemplateBox(
        api,
        "Blacklist reply template",
        "Tokens: [guild] [reason]. Checks /who, target, mouseover, and <Guild> tags.",
        function()
            return db.blacklistTemplate or Const.DEFAULT_BLACKLIST_WHISPER
        end,
        function(value)
            db.blacklistTemplate = value
            Apply()
        end
    )

    AddGuildIgnoreControls(api)
end

function Options.Setup()
    if Options.ready then
        return
    end
    local Lib = SettingsLib()
    if not Lib or not Lib.RegisterModule then
        return
    end
    Lib:RegisterModule({
        id = "LFG",
        title = "Xius LFG",
        menuTitle = "LFG",
        group = "Utilities & System",
        order = 45,
        slashCommands = { "/xlfg", "/xiuslfg", "/xchat", "/xiuschat" },
        hidePageTitle = true,
        noCache = true,
        activeSubTab = "lfg",
        subTabs = SUB_TABS,
        defaults = Const.DEFAULTS,
        getDB = function()
            return DB()
        end,
        resetTip = "Restore settings for the active tab. Saved conversations and browse filters stay.",
        onResetDefaults = function(spec)
            local tabId = spec and spec.activeSubTab or "lfg"
            if tabId == "rides" then
                local settings = ns.Rides.Settings()
                settings.enabled, settings.WUBER, settings.WYFT = false, true, true
                ns.Rides.Sync()
                RefreshPage("rides")
                return
            end
            if tabId == "chat" and ns.Chat and ns.Chat.Options and ns.Chat.Options.ResetDefaults then
                ns.Chat.Options.ResetDefaults()
                RefreshPage("chat")
                return
            end
            Fn.ResetOptions()
            RefreshPage("lfg")
        end,
        buildContent = function(_, api, spec, tabId)
            local subTab = tabId or (spec and spec.activeSubTab) or "lfg"
            if subTab == "rides" then
                ns.Rides.BuildOptions(api, function() RefreshPage("rides") end)
                return
            end
            if subTab == "chat" then
                if ns.Chat and ns.Chat.Options and ns.Chat.Options.BuildChatTab then
                    ns.Chat.Options.BuildChatTab(api)
                else
                    api:AddNote("Chat module is still loading.")
                end
                return
            end
            local db = DB()
            if not db then
                api:AddNote("Xius LFG is still loading.")
                return
            end
            BuildFeaturesTab(api, db)
            api:AddSection("Custom Whispers")
            BuildWhispersTab(api, db)
        end,
    })
    Options.ready = true
end

local function EnsureFallback()
    if fallbackFrame then
        return fallbackFrame
    end
    local Style = ns.Style
    local f = Style.CreateSidePanel(UIParent, "XiusLFGFallbackOptions")
    f:SetSize(360, 160)
    f:SetPoint("CENTER")
    f:SetFrameStrata("DIALOG")
    f:SetMovable(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    f:Hide()

    local title = Style.Label(f, Const.TITLE or "Xius LFG", "XiusLFGActivityTitleFont")
    title:SetPoint("TOP", 0, -14)

    local note = Style.Label(f, "Enable XiusCore for full settings, or use /xlfg.", "XiusLFGTextFont")
    note:SetPoint("TOP", 0, -52)
    note:SetWidth(320)
    note:SetJustifyH("CENTER")
    note:SetWordWrap(true)

    local close = Style.CreateDarkButton(f, "Close", "GameFontNormal")
    close:SetSize(90, 26)
    close:SetPoint("BOTTOM", 0, 16)
    close:SetScript("OnClick", function()
        f:Hide()
    end)

    if _G.UISpecialFrames then
        _G.UISpecialFrames[#_G.UISpecialFrames + 1] = "XiusLFGFallbackOptions"
    end
    fallbackFrame = f
    return f
end

function Options.Open(subTab)
    if CoreLoaded() then
        if not Options.ready then
            Options.Setup()
        end
        local Lib = SettingsLib()
        if Lib and Lib.OpenModule then
            Lib:OpenModule("LFG", subTab)
            return
        end
    end
    EnsureFallback():Show()
end

function Options.OnLoaded()
    if CoreLoaded() then
        Options.Setup()
    end
end
