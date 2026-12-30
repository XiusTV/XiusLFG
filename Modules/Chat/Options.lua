--[[
    Xius Chat — Options
    Registers the Chat page inside Xius Core.
]]

local addonName, rootNS = ...
rootNS.Chat = rootNS.Chat or {}
local ns = rootNS.Chat

local Fn = ns.Fn
local Options = ns.Options

local pcall = pcall
local tonumber = tonumber
local CreateFrame = CreateFrame
local UIParent = UIParent

local fallbackFrame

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

local function DB()
    return Fn.Settings()
end

local function Apply()
    Fn.ApplyEnabled()
    if ns.History and ns.History.OnLoaded then
        ns.History.OnLoaded()
    end
    if ns.UI and ns.UI.ApplySettings then
        ns.UI.ApplySettings()
    end
end

local function BuildPage(api, db)
    api:AddSection("Enable")
    api:AddCheckbox("Enable Xius Chat", function()
        return db.enabled ~= false
    end, function(value)
        db.enabled = value and true or false
        Apply()
    end, "Turns the messenger window, capture, and notifications on or off. Default chat stays available either way.")

    api:AddCheckbox("Show chat corner button", function()
        return db.floating ~= false
    end, function(value)
        db.floating = value and true or false
        Apply()
    end, "Shows the Xius Chat medallion in the top-right corner of the default chat window. Left-click opens or closes chat, right-click opens options, Shift-click marks all read.")

    api:AddSection("History")
    api:AddSlider("Messages kept per conversation", 50, 1000, 25, function()
        return tonumber(db.historyLimit) or 200
    end, function(value)
        db.historyLimit = value
        Apply()
    end, "Caps saved history so SavedVariables stay small.")

    api:AddCheckbox("Share history and watched channels across characters", function()
        return db.shareAcrossChars and true or false
    end, function(value)
        db.shareAcrossChars = value and true or false
        Apply()
    end, "When off, history, drafts, and watched channels stay on this character.")

    api:AddSection("Appearance")
    api:AddSlider("Font size", 10, 18, 1, function()
        return tonumber(db.fontSize) or 13
    end, function(value)
        db.fontSize = value
        Apply()
    end, "Chat log font size.")

    api:AddSlider("Window scale", 0.75, 1.35, 0.05, function()
        return tonumber(db.scale) or 1
    end, function(value)
        db.scale = value
        Apply()
    end, "Overall scale of the Xius Chat window.")

    api:AddCheckbox("Show timestamps", function()
        return db.showTimestamps ~= false
    end, function(value)
        db.showTimestamps = value and true or false
        Apply()
    end, "Prefixes each line with the local time.")

    api:AddSection("Notifications & Filters")
    api:AddCheckbox("Whisper sound notifications", function()
        return db.sound ~= false
    end, function(value)
        db.sound = value and true or false
    end, "Plays a sound for incoming whispers only. Party, raid, guild, and channel messages stay silent.")

    api:AddCheckbox("Spam filter", function()
        return db.spamFilter ~= false
    end, function(value)
        db.spamFilter = value and true or false
    end, "Skips repeated identical lines from the same sender.")

    api:AddCheckbox("Quick-reply button", function()
        return db.quickReply ~= false
    end, function(value)
        db.quickReply = value and true or false
        Apply()
    end, "Shows a reply button beside Send that quotes the last message.")

    api:AddSection("Window")
    api:AddButtonRow("Toggle Xius Chat", "Toggle", function()
        if ns.UI.Toggle then
            ns.UI.Toggle()
        end
    end, "Opens or closes the messenger. Slash: /xchat")
end

function Options.BuildChatTab(api)
    local db = DB()
    if not db then
        api:AddNote("Xius Chat is still loading.")
        return
    end
    BuildPage(api, db)
end

function Options.ResetDefaults()
    local db = DB()
    local defaults = ns.Const.DEFAULTS
    db.enabled = defaults.enabled
    db.historyLimit = defaults.historyLimit
    db.fontSize = defaults.fontSize
    db.scale = defaults.scale
    db.sound = defaults.sound
    db.spamFilter = defaults.spamFilter
    db.quickReply = defaults.quickReply
    db.shareAcrossChars = defaults.shareAcrossChars
    db.floating = defaults.floating
    db.showTimestamps = defaults.showTimestamps
    Apply()
end

function Options.Setup()
    -- Registered inside XiusLFG/Options.lua as the "Chat" sub-tab on the "LFG" page.
    Options.ready = true
end

local function EnsureFallback()
    if fallbackFrame then
        return fallbackFrame
    end
    local f = CreateFrame("Frame", "XiusChatFallbackOptions", UIParent)
    f:SetSize(360, 160)
    f:SetPoint("CENTER")
    f:SetFrameStrata("DIALOG")
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    f:Hide()
    local bg = f:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0.06, 0.06, 0.08, 0.95)
    local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOP", 0, -14)
    title:SetText("Xius Chat")
    title:SetTextColor(1, 0.82, 0)
    local note = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    note:SetPoint("TOP", 0, -48)
    note:SetWidth(300)
    note:SetText("Enable Xius Core for the full settings panel.\n\nSlash: /xchat")
    local close = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    close:SetSize(80, 22)
    close:SetPoint("BOTTOM", 0, 16)
    close:SetText("Close")
    close:SetScript("OnClick", function()
        f:Hide()
    end)
    if _G.UISpecialFrames then
        _G.UISpecialFrames[#_G.UISpecialFrames + 1] = "XiusChatFallbackOptions"
    end
    fallbackFrame = f
    return f
end

function Options.Open()
    if CoreLoaded() then
        local Lib = SettingsLib()
        if Lib and Lib.OpenModule then
            Lib:OpenModule("LFG", "chat")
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
