local _, ns = ...
local Rides, Wire = ns.Rides, ns.Rides.Wire
local CreateFrame, InCombatLockdown = CreateFrame, InCombatLockdown
local attachments = setmetatable({}, {__mode = "k"})
local observed = setmetatable({}, {__mode = "k"})
local events = CreateFrame("Frame")
local pending = false

local DEFAULT_WIDE_W = 1000
local DEFAULT_WIDE_H = 600

local function locked()
    return InCombatLockdown and InCombatLockdown()
end

local function defer()
    pending = true
    events:RegisterEvent("PLAYER_REGEN_ENABLED")
end

local function stockPanels()
    return {LFGListingFrame, LFGWhoListFrame, LFGBrowseFrame}
end

local function wideDimensions()
    local char = ns.Browse and ns.Browse.CharSettings and ns.Browse.CharSettings()
    local w = (char and Wire.Number(char.browseWidth, 1600)) or DEFAULT_WIDE_W
    local h = (char and Wire.Number(char.browseHeight, 1000)) or DEFAULT_WIDE_H
    if w < 900 then w = DEFAULT_WIDE_W end
    if h < 450 then h = DEFAULT_WIDE_H end
    return w, h
end

local function captureStockSize(finder, data)
    if data.stockW and data.stockH then return end
    if LFGBrowseFrame and LFGBrowseFrame:IsShown() then return end
    local w, h = finder:GetSize()
    if not Wire.Hidden(w) and not Wire.Hidden(h) and type(w) == "number" and type(h) == "number" and w > 0 and h > 0 then
        if w < 700 then
            data.stockW, data.stockH = math.floor(w + 0.5), math.floor(h + 0.5)
        end
    end
end

local function applyWideSize(finder, data)
    if locked() or not finder then return end
    captureStockSize(finder, data)
    local w, h = wideDimensions()
    pcall(finder.SetSize, finder, w, h)
end

local function restoreStockSize(finder, data)
    if locked() or not finder then return end
    if LFGBrowseFrame and LFGBrowseFrame:IsShown() then
        return
    end
    local w = data.stockW or 384
    local h = data.stockH or 480
    pcall(finder.SetSize, finder, w, h)
end

function Rides.IsFinderActive()
    local finder = LFGParentFrame
    local data = finder and attachments[finder]
    return data ~= nil and data.active == true
end

local function close(finder, data, restore)
    if locked() then
        data.wantClose = true
        data.wantRestore = restore
        defer()
        return
    end
    data.wantClose, data.wantRestore = nil, nil
    if not data.active then return end
    data.active = false
    data.panel:Hide()
    if restore and data.previous then
        data.previous:Show()
    end
    data.previous = nil
    restoreStockSize(finder, data)
    if ns.Shell and ns.Shell.SyncActiveTab then
        ns.Shell.SyncActiveTab(finder)
    end
end

local function attach(finder)
    if attachments[finder] then return attachments[finder] end
    if locked() then defer() return nil end
    local panels = stockPanels()
    if not panels[1] or not panels[2] or not panels[3] then return nil end
    local data = {}
    attachments[finder] = data
    captureStockSize(finder, data)
    if ns.Shell and ns.Shell.Ensure then
        ns.Shell.Ensure(finder)
    end
    data.panel = Rides.BuildFinder(finder, panels[1], false)
    for _, panel in ipairs(panels) do
        panel:HookScript("OnShow", function()
            close(finder, data, false)
            if ns.Shell and ns.Shell.SyncActiveTab then
                ns.Shell.SyncActiveTab(finder)
            end
        end)
    end
    finder:HookScript("OnHide", function() close(finder, data, true) end)
    return data
end

function Rides.ActivateTab(finder)
    finder = finder or LFGParentFrame
    if locked() or not finder then defer() return false end
    if not Rides.Settings().enabled then return false end
    local data = attach(finder)
    if not data then return false end
    if data.active then return true end
    data.active = true
    local panels = stockPanels()
    for _, panel in ipairs(panels) do
        if panel and panel:IsShown() then data.previous = panel end
        if panel then panel:Hide() end
    end
    applyWideSize(finder, data)
    data.panel:Refresh()
    data.panel:Show()
    if ns.Shell and ns.Shell.SyncActiveTab then
        ns.Shell.SyncActiveTab(finder)
    end
    return true
end

function Rides.DeactivateTab(finder, restore)
    finder = finder or LFGParentFrame
    local data = finder and attachments[finder]
    if data then
        close(finder, data, restore)
    end
end

function Rides.SyncFinder()
    if locked() then defer() return end
    local finder = LFGParentFrame
    if not finder then return end
    if not observed[finder] then
        observed[finder] = true
        finder:HookScript("OnShow", function() Rides.SyncFinder() end)
    end
    if ns.Shell and ns.Shell.Ensure then
        ns.Shell.Ensure(finder)
    end
    local data = attach(finder)
    if not data then return end
    if data.wantClose then close(finder, data, data.wantRestore) end
    if not Rides.Settings().enabled then
        close(finder, data, true)
    end
    if ns.Shell and ns.Shell.SyncActiveTab then
        ns.Shell.SyncActiveTab(finder)
    end
end

events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("ADDON_LOADED")
events:SetScript("OnEvent", function(self, event)
    if event == "PLAYER_REGEN_ENABLED" then
        self:UnregisterEvent(event)
        if pending then pending = false Rides.SyncFinder() end
    else
        Rides.SyncFinder()
    end
end)
if IsLoggedIn and IsLoggedIn() then Rides.SyncFinder() end
