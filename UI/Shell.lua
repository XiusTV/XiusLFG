--[[
    Xius LFG — Warm Blizzard Outer Frame & Native Side-Tab Chrome
    Preserves Blizzard's exact native right-edge side tabs and default order
    (Listing -> Browse -> Who), attaches the 4th Rides tab directly below them
    using Blizzard's native common-sidetab atlases, and provides a clean
    outer gold/bronze border with a top-right UIPanelCloseButton (no custom
    top title bar on Browse or Rides).
    All Blizzard-frame metadata is stored in weak-keyed side tables.
]]

local _, ns = ...

ns.Shell = ns.Shell or {}
local Shell = ns.Shell
local Style = ns.Style
local Fn = ns.Fn

local pairs = pairs
local ipairs = ipairs
local pcall = pcall
local type = type
local max = math.max
local sort = table.sort
local unpack = unpack

local CreateFrame = CreateFrame
local GameTooltip = GameTooltip

Shell.HEADER_H = 0
Shell.CLOSE_RESERVE = 30
Shell.BORDER_WARM = { 0.651, 0.525, 0.322, 0.96 }   -- #A68652 gold/bronze outer bevel
Shell.BORDER_CLASSIC = { 0.86, 0.72, 0.34, 0.95 }   -- XiusCore CLASSIC_BORDER
Shell.BG_WARM = { 0.070, 0.060, 0.060, 0.88 }       -- XiusCore Lib.CHARCOAL translucent dark

-- Blizzard's default LFG tab order: Listing (1), Browse (2), Who (3), then Rides (4) below
Shell.TAB_ORDER = { "listing", "browse", "who", "rides" }

local shellByFinder = setmetatable({}, { __mode = "k" })
local hiddenChrome = setmetatable({}, { __mode = "k" })
local themeHooked = false

local function SettingsLib()
    return _G.XiusCoreSettingsLib or _G.XiusUISettingsLib
end

local function HideRegionSafe(region)
    if not region or Fn.Hidden(region) then
        return
    end
    hiddenChrome[region] = true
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

local PARENT_GLOBALS = {
    "LFGParentFramePortrait",
    "LFGParentFramePortraitFrame",
    "LFGParentFrameIcon",
    "LFGParentFrameCloseButton",
    "LFGParentFrameBackground",
    "LFGParentFrameTitleText",
}

local PARENT_FIELDS = {
    "PortraitContainer",
    "NineSlice",
    "TitleBg",
    "TitleContainer",
    "TopTileStreaks",
    "CloseButton",
    "Bg",
}

function Shell.HideBlizzardChrome(finder)
    if not finder or Fn.InCombatLocked() then
        return
    end
    -- Hide protruding portrait/title/border chrome on LFGParentFrame,
    -- while intentionally preserving Blizzard's 3 native right-edge side tabs!
    for i = 1, #PARENT_GLOBALS do
        HideRegionSafe(_G[PARENT_GLOBALS[i]])
    end
    if type(finder) == "table" then
        for i = 1, #PARENT_FIELDS do
            HideRegionSafe(finder[PARENT_FIELDS[i]])
        end
    end

    local stockFrames = { _G.LFGBrowseFrame, _G.LFGListingFrame, _G.LFGWhoListFrame }
    local chromeKeys = { "PortraitContainer", "NineSlice", "TitleBg", "TitleContainer", "TopTileStreaks", "CloseButton" }
    for i = 1, #stockFrames do
        local sf = stockFrames[i]
        if type(sf) == "table" then
            for j = 1, #chromeKeys do
                HideRegionSafe(sf[chromeKeys[j]])
            end
        end
    end
end

local function FindNativeSideTabs(finder)
    if not finder or type(finder.GetChildren) ~= "function" then
        return nil
    end
    local ok, children = pcall(function() return { finder:GetChildren() } end)
    if not ok or type(children) ~= "table" then
        return nil
    end
    local found = {}
    for _, child in ipairs(children) do
        local name = child.GetName and child:GetName()
        local kind = child.GetObjectType and child:GetObjectType()
        local w = child.GetWidth and Fn.Num(child:GetWidth())
        local h = child.GetHeight and Fn.Num(child:GetHeight())
        local top = child.GetTop and Fn.Num(child:GetTop())
        if not Fn.Hidden(name) and not Fn.Hidden(kind) and not name and kind == "Frame"
            and w and h and top and w >= 50 and w <= 60 and h >= 50 and h <= 60 then
            found[#found + 1] = { frame = child, top = top, height = h }
        end
    end
    if #found ~= 3 then
        return nil
    end
    -- Preserve Blizzard's exact top-to-bottom vertical order (1: Listing, 2: Browse, 3: Who)
    sort(found, function(a, b) return a.top > b.top end)
    return found
end

function Shell.ApplyTheme(data)
    if not data or not data.frame then
        return
    end
    local lib = SettingsLib()
    local classic = lib and lib.IsClassicTheme and select(2, pcall(lib.IsClassicTheme, lib)) == true
    if Style.ApplyXiusOuterTheme then
        Style.ApplyXiusOuterTheme(data.frame, classic)
    end
end

local function RegisterThemeHook()
    if themeHooked then
        return
    end
    local lib = SettingsLib()
    if lib and lib.RegisterThemeCallback then
        themeHooked = true
        pcall(lib.RegisterThemeCallback, lib, "XiusLFG_Shell", function()
            for _, data in pairs(shellByFinder) do
                Shell.ApplyTheme(data)
            end
        end)
    end
end

local function AnchorRidesSideTab(data)
    if not data or not data.ridesTab then
        return
    end
    data.ridesTab:ClearAllPoints()
    if data.nativeTabs and data.nativeTabs[3] and data.nativeTabs[3].frame then
        local gap = data.tabGap or 0
        data.ridesTab:SetPoint("TOPLEFT", data.nativeTabs[3].frame, "BOTTOMLEFT", 0, -gap)
    else
        data.ridesTab:SetPoint("TOPLEFT", data.frame, "TOPRIGHT", -2, -210)
    end
end

function Shell.SelectTab(key, finder)
    finder = finder or _G.LFGParentFrame
    if not finder or Fn.InCombatLocked() then
        return false
    end
    local data = Shell.Ensure(finder)
    if not data then
        return false
    end
    if key == "rides" then
        if not (ns.Rides and ns.Rides.Settings and ns.Rides.Settings().enabled) then
            return false
        end
        if ns.Rides.ActivateTab then
            ns.Rides.ActivateTab(finder)
        end
        data.activeTab = "rides"
        Shell.SyncActiveTab(finder)
        return true
    end

    if ns.Rides and ns.Rides.DeactivateTab then
        ns.Rides.DeactivateTab(finder, false)
    end

    local tabMap = {
        listing = { idx = _G.LFGPARENT_LISTING_TAB_INDEX or 1, frame = _G.LFGListingFrame },
        browse = { idx = _G.LFGPARENT_BROWSING_TAB_INDEX or 2, frame = _G.LFGBrowseFrame },
        who = { idx = _G.LFGPARENT_WHO_TAB_INDEX or 3, frame = _G.LFGWhoListFrame },
    }
    local target = tabMap[key]
    if not target then
        return false
    end
    if type(_G.LFGVanilla_ShowFrame) == "function" then
        pcall(_G.LFGVanilla_ShowFrame, target.idx)
    else
        for k, info in pairs(tabMap) do
            if info.frame then
                if k == key then
                    info.frame:Show()
                else
                    info.frame:Hide()
                end
            end
        end
    end
    data.activeTab = key
    Shell.HideBlizzardChrome(finder)
    Shell.SyncActiveTab(finder)
    return true
end

function Shell.SyncActiveTab(finder)
    finder = finder or _G.LFGParentFrame
    local data = finder and shellByFinder[finder]
    if not data then
        return
    end
    local active = data.activeTab or "browse"
    if ns.Rides and ns.Rides.IsFinderActive and ns.Rides.IsFinderActive() then
        active = "rides"
    elseif _G.LFGBrowseFrame and _G.LFGBrowseFrame:IsShown() then
        active = "browse"
    elseif _G.LFGListingFrame and _G.LFGListingFrame:IsShown() then
        active = "listing"
    elseif _G.LFGWhoListFrame and _G.LFGWhoListFrame:IsShown() then
        active = "who"
    end
    data.activeTab = active

    local ridesEnabled = ns.Rides and ns.Rides.Settings and ns.Rides.Settings().enabled == true
    if data.ridesTab then
        data.ridesTab:SetShown(ridesEnabled)
        AnchorRidesSideTab(data)
    end
    if data.ridesSelected then
        data.ridesSelected:SetShown(ridesEnabled and active == "rides")
    end
end

function Shell.Ensure(finder)
    finder = finder or _G.LFGParentFrame
    if not finder then
        return nil
    end
    if shellByFinder[finder] then
        Shell.HideBlizzardChrome(finder)
        Shell.SyncActiveTab(finder)
        return shellByFinder[finder]
    end
    if Fn.InCombatLocked() then
        return nil
    end

    Style.EnsureFonts()
    RegisterThemeHook()

    local baseLevel = (finder.GetFrameLevel and Fn.Num(finder:GetFrameLevel())) or 1

    -- Exact XiusCore Blizzard Modern outer frame (SettingsFrameTemplate metallic NineSlice + gradient bg)
    local frame = Style.CreateXiusOuterFrame and Style.CreateXiusOuterFrame(finder)
        or CreateFrame("Frame", nil, finder, _G.BackdropTemplateMixin and "BackdropTemplate" or nil)
    frame:SetPoint("TOPLEFT", finder, "TOPLEFT", 0, 0)
    frame:SetPoint("BOTTOMRIGHT", finder, "BOTTOMRIGHT", 0, 0)
    frame:SetFrameLevel(max(1, baseLevel))
    frame:EnableMouse(false)

    -- Classic Blizzard UIPanelCloseButton tucked cleanly inside the top-right corner
    local okClose, closeBtn = pcall(CreateFrame, "Button", nil, finder, "UIPanelCloseButton")
    if not (okClose and closeBtn) then
        closeBtn = Style.CreateBlizzardButton(finder, "X", 22, 22)
    else
        closeBtn:SetSize(24, 24)
    end
    closeBtn:SetFrameLevel(baseLevel + 50)
    closeBtn:SetPoint("TOPRIGHT", finder, "TOPRIGHT", -4, -4)
    closeBtn:SetScript("OnClick", function()
        if not Fn.InCombatLocked() and finder and finder.Hide then
            pcall(finder.Hide, finder)
        end
    end)

    -- Detect Blizzard's 3 native side tabs in their exact default order (Listing, Browse, Who)
    -- and attach our 4th Rides tab directly below them using Blizzard's native common-sidetab chrome.
    local nativeTabs = FindNativeSideTabs(finder)
    local tabGap = 0
    if nativeTabs then
        tabGap = nativeTabs[2].top - nativeTabs[3].top - nativeTabs[2].height
        if tabGap < 0 or tabGap > 30 then
            tabGap = 0
        end
    end

    local ridesTab = CreateFrame("Button", nil, finder)
    ridesTab:SetSize(55, 55)
    ridesTab:SetFrameLevel(baseLevel + 42)
    local bg = ridesTab:CreateTexture(nil, "BACKGROUND")
    bg:SetPoint("CENTER")
    if Style.HasAtlas("common-sidetab") then
        bg:SetAtlas("common-sidetab", true)
    else
        bg:SetSize(55, 55)
        bg:SetTexture("Interface\\SpellBook\\SpellBook-SkillLineTab")
    end
    local icon = ridesTab:CreateTexture(nil, "ARTWORK")
    icon:SetSize(44, 44)
    icon:SetPoint("CENTER", -3, 0)
    icon:SetTexture("Interface\\Icons\\Ability_Mount_RidingHorse")
    local selected = ridesTab:CreateTexture(nil, "OVERLAY")
    selected:SetPoint("CENTER")
    if Style.HasAtlas("common-sidetab-selected") then
        selected:SetAtlas("common-sidetab-selected", true)
    else
        selected:SetSize(55, 55)
        selected:SetTexture("Interface\\Buttons\\CheckButtonHilight")
    end
    selected:Hide()
    local highlight = ridesTab:CreateTexture(nil, "HIGHLIGHT")
    highlight:SetPoint("CENTER")
    if Style.HasAtlas("common-sidetab-hover") then
        highlight:SetAtlas("common-sidetab-hover", true)
    else
        highlight:SetSize(55, 55)
        highlight:SetTexture("Interface\\Buttons\\ButtonHilight-Square")
    end
    ridesTab:SetScript("OnEnter", function(self)
        if GameTooltip then
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText("Rides", 1, 209 / 255, 0)
            GameTooltip:AddLine("Wuber / Open Market & Wyft Rides, Portals, and Food & Water", 1, 1, 1, true)
            GameTooltip:Show()
        end
    end)
    ridesTab:SetScript("OnLeave", function()
        if GameTooltip then GameTooltip:Hide() end
    end)
    ridesTab:SetScript("OnClick", function()
        Shell.SelectTab("rides", finder)
    end)

    local data = {
        finder = finder,
        frame = frame,
        closeBtn = closeBtn,
        nativeTabs = nativeTabs,
        tabGap = tabGap,
        ridesTab = ridesTab,
        ridesBg = bg,
        ridesSelected = selected,
        activeTab = "browse",
    }
    shellByFinder[finder] = data

    Shell.ApplyTheme(data)
    Shell.HideBlizzardChrome(finder)
    Shell.SyncActiveTab(finder)

    finder:HookScript("OnShow", function()
        Shell.HideBlizzardChrome(finder)
        Shell.SyncActiveTab(finder)
    end)

    return data
end

function Shell.Get(finder)
    finder = finder or _G.LFGParentFrame
    return finder and shellByFinder[finder] or nil
end

function Shell.IsChromeHidden(region)
    return region ~= nil and hiddenChrome[region] == true
end
