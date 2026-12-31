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

local function anchorRidesTab(data)
    if not data or not data.tab or not data.anchorTab then return end
    data.tab:ClearAllPoints()
    data.tab:SetPoint("TOPLEFT", data.anchorTab, "BOTTOMLEFT", 0, -(data.tabGap or 0))
end

local function applyWideSize(finder, data)
    if locked() or not finder then return end
    captureStockSize(finder, data)
    local w, h = wideDimensions()
    pcall(finder.SetSize, finder, w, h)
    anchorRidesTab(data)
end

local function restoreStockSize(finder, data)
    if locked() or not finder then return end
    if LFGBrowseFrame and LFGBrowseFrame:IsShown() then
        anchorRidesTab(data)
        return
    end
    local w = data.stockW or 384
    local h = data.stockH or 480
    pcall(finder.SetSize, finder, w, h)
    anchorRidesTab(data)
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
    data.selected:Hide()
    if restore and data.previous then
        data.previous:Show()
    end
    data.previous = nil
    restoreStockSize(finder, data)
end

local function tabs(finder)
    local found = {}
    for _, child in ipairs({finder:GetChildren()}) do
        local name, kind = child:GetName(), child:GetObjectType()
        local width, height, top = child:GetWidth(), child:GetHeight(), child:GetTop()
        if not Wire.Hidden(name) and not Wire.Hidden(kind) and not Wire.Hidden(width)
            and not Wire.Hidden(height) and not Wire.Hidden(top) and not name and kind == "Frame"
            and type(width) == "number" and type(height) == "number" and type(top) == "number"
            and width >= 50 and width <= 60 and height >= 50 and height <= 60 then
            found[#found + 1] = {frame = child, top = top, height = height}
        end
    end
    if #found ~= 3 then return nil end
    table.sort(found, function(a, b) return a.top > b.top end)
    return found
end

local function attach(finder)
    if attachments[finder] then return attachments[finder] end
    if locked() then defer() return nil end
    local stock, panels = tabs(finder), stockPanels()
    if not stock or not panels[1] or not panels[2] or not panels[3] then return nil end
    local data = {}
    attachments[finder] = data
    captureStockSize(finder, data)
    data.anchorTab = stock[3].frame
    data.tabGap = stock[2].top - stock[3].top - stock[2].height
    data.panel = Rides.BuildFinder(finder, panels[1], false)

    local tab = CreateFrame("Button", nil, finder)
    data.tab = tab
    tab:SetSize(55, 55)
    anchorRidesTab(data)
    local background = tab:CreateTexture(nil, "BACKGROUND")
    background:SetPoint("CENTER")
    background:SetAtlas("common-sidetab", true)
    local icon = tab:CreateTexture(nil, "ARTWORK")
    icon:SetSize(44, 44)
    icon:SetPoint("CENTER", -3, 0)
    icon:SetTexture("Interface\\Icons\\Ability_Mount_RidingHorse")
    local selected = tab:CreateTexture(nil, "OVERLAY")
    data.selected = selected
    selected:SetPoint("CENTER")
    selected:SetAtlas("common-sidetab-selected", true)
    selected:Hide()
    local highlight = tab:CreateTexture(nil, "HIGHLIGHT")
    highlight:SetPoint("CENTER")
    highlight:SetAtlas("common-sidetab-hover", true)
    tab:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText("Rides")
        GameTooltip:AddLine("Find and request rides via Wuber / Open Market and Wyft", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    tab:SetScript("OnLeave", function() GameTooltip:Hide() end)
    tab:SetScript("OnClick", function()
        if locked() then defer() return end
        if not Rides.Settings().enabled then return end
        if data.active then return end
        data.active = true
        for _, panel in ipairs(panels) do
            if panel:IsShown() then data.previous = panel end
            panel:Hide()
        end
        applyWideSize(finder, data)
        data.panel:Refresh()
        data.panel:Show()
        selected:Show()
    end)
    for _, panel in ipairs(panels) do
        panel:HookScript("OnShow", function() close(finder, data, false) end)
    end
    finder:HookScript("OnHide", function() close(finder, data, true) end)
    return data
end

function Rides.SyncFinder()
    if locked() then defer() return end
    local finder = LFGParentFrame
    if not finder then return end
    if not observed[finder] then
        observed[finder] = true
        finder:HookScript("OnShow", function() Rides.SyncFinder() end)
    end
    local data = attach(finder)
    if not data then return end
    if data.wantClose then close(finder, data, data.wantRestore) end
    if Rides.Settings().enabled then
        data.tab:Show()
    else
        close(finder, data, true)
        data.tab:Hide()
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
