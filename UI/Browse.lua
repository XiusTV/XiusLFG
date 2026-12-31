--[[
    Xius LFG — Groups | Players browser embedded in Group Finder Browse.
    Warm Group Finder chrome; preserves native top controls while replacing result chrome.
]]

local addonName, ns = ...

local frameFlags = {
    lFGAdded = setmetatable({}, { __mode = "k" }),
}
local Browse = ns.Browse
local Filters = ns.Filters
local Listings = ns.Listings
local Proximity = ns.Proximity
local Style = ns.Style
local Fn = ns.Fn
local Const = ns.Const

local C = Style.COLORS

local type = type
local pairs = pairs
local ipairs = ipairs
local next = next
local pcall = pcall
local tostring = tostring
local tonumber = tonumber
local unpack = unpack
local insert = table.insert
local remove = table.remove
local wipe = table.wipe
local sort = table.sort
local floor = math.floor
local ceil = math.ceil
local max = math.max
local min = math.min
local abs = math.abs
local format = string.format

local DEFAULT_W, DEFAULT_H = 1000, 600
local MIN_W, MIN_H = 900, 450
local MAX_W, MAX_H = 1600, 1000
local PANE_GAP = 10
local FOOTER_PADDING = 8
local WHISPER_BUTTON_H = 30
local FOOTER_H = WHISPER_BUTTON_H + FOOTER_PADDING * 2 -- 46
local HEADER_H = 30
local SUBFILTER_H = 42
local ROW_BASE_H = 44
local ROW_NOTE_EXTRA_H = 18
local SCROLL_W = 9
local SCROLL_GAP = 2
local SCROLL_RESERVE = SCROLL_W + SCROLL_GAP + 1 -- 12
local SEARCH_CONTROL_GAP = 10
local DETAIL_WIDTH = 328
local DETAIL_MIN_W = 180
local DETAIL_TAB_GAP = 56
local DETAIL_SIDE_GAP = 8
local WHISPER_MIN_H, WHISPER_MAX_H, WHISPER_GAP = 155, 306, 8
local WHISPER_SIDE_W, WHISPER_SIDE_MIN_W = 438, 252

local ROLE_KEYS = { "TANK", "HEALER", "DAMAGER" }
local ROLE_LABELS = { TANK = "Tank", HEALER = "Healer", DAMAGER = "DPS" }
local ROLE_EXCLUSIVES = { TANK = true, HEALER = true, DAMAGER = false }
local PROXIMITY_COLORS = Style.PROXIMITY_COLORS
local H = {}

local mainFrame
local headerBackground, headerFill, filterFill
local browseHost
local parentFrame
local listingFrame
local eventFrame
local attachWatcher
local attached
local selectedEntry
local refreshQueued
local groupsPane, playersPane
local footerLabel, whisperBtn, settingsBtn
local filterTray, clearBtn, levelRow, minLevelEdit, maxLevelEdit
local classButtons = {}
local playstyleDropDown
local refreshBtnOrigPoints
local refreshBtnMoved = false
local stockWidth, stockHeight
local sizingBrowse = false
local resizingActive = false
local resizeReady = false
local savedResizeBounds
local pendingResizeStop = false
local pendingResizeReset = false
local resizeHandle
local dragHandle
local combatDeferred = {}

---------------------------------------------------------------------------
-- Helpers
---------------------------------------------------------------------------

function Browse.ChatRestricted()
    local fn = _G.C_ChatInfo and _G.C_ChatInfo.InChatMessagingLockdown
    if type(fn) ~= "function" then
        return false
    end
    local ok, locked = pcall(fn)
    return ok and Fn.Readable(locked, "boolean") == true
end

function Browse.CompareUTF8(left, right)
    left, right = tostring(left or ""), tostring(right or "")
    if _G.strcmputf8i then
        return _G.strcmputf8i(left, right)
    end
    if left == right then
        return 0
    end
    return left < right and -1 or 1
end

function Browse.ClassColor(name, classFile)
    name = Fn.Text(name) or "?"
    classFile = Fn.Text(classFile)
    if classFile and _G.RAID_CLASS_COLORS and _G.RAID_CLASS_COLORS[classFile] then
        local c = _G.RAID_CLASS_COLORS[classFile]
        return format("|cff%02x%02x%02x%s|r", floor(c.r * 255), floor(c.g * 255), floor(c.b * 255), name)
    end
    return name
end

function Browse.NoteSnippet(entry)
    local text = Filters.GetListingNote(entry) or Fn.Text(entry.comment) or Fn.Text(entry.title)
    if not text then
        return ""
    end
    text = text:gsub("%s+", " "):match("^%s*(.-)%s*$") or text
    if #text > 64 then
        return text:sub(1, 61) .. "..."
    end
    return text
end

function Browse.CharSettings()
    return Fn.EnsureCharDB()
end

function Browse.SetClassIcon(texture, classFile)
    return Style.SetClassIcon(texture, classFile)
end

function Browse.QueueRefresh()
    if refreshQueued then
        return
    end
    refreshQueued = true
    if _G.C_Timer and _G.C_Timer.After then
        _G.C_Timer.After(0, function()
            refreshQueued = false
            Browse.Refresh()
        end)
    else
        refreshQueued = false
        Browse.Refresh()
    end
end

function H.GetBrowseCategory()
    local dd = browseHost and browseHost.CategoryDropdown
    if dd and type(dd.GetValue) == "function" then
        local ok, val = pcall(dd.GetValue, dd)
        val = ok and Fn.Num(val) or nil
        if val then
            return val
        end
    end
    return 2
end

function H.ActivityLabel(entry)
    local activities = entry.activities
    if not activities or #activities == 0 then
        return entry.activity or "—"
    end
    if #activities == 1 then
        return activities[1]
    end
    return format("%s +%d", activities[1], #activities - 1)
end

function H.AttachTooltip(frame, titleOrFn, textOrFn)
    frame:SetScript("OnEnter", function(self)
        local tt = _G.GameTooltip
        if not tt then
            return
        end
        tt:SetOwner(self, "ANCHOR_RIGHT")
        local title = type(titleOrFn) == "function" and titleOrFn() or titleOrFn
        local body = type(textOrFn) == "function" and textOrFn() or textOrFn
        if _G.NORMAL_FONT_COLOR then
            tt:SetText(title or "", _G.NORMAL_FONT_COLOR:GetRGB())
        else
            tt:SetText(title or "", 1, 0.82, 0)
        end
        if body and body ~= "" then
            tt:AddLine(body, 0.86, 0.86, 0.86, true)
        end
        tt:Show()
    end)
    frame:SetScript("OnLeave", function(self)
        if _G.GameTooltip and _G.GameTooltip:IsOwned(self) then
            _G.GameTooltip:Hide()
        end
    end)
end

function H.ClassDisplayName(classFile)
    if classFile and _G.LOCALIZED_CLASS_NAMES_MALE and _G.LOCALIZED_CLASS_NAMES_MALE[classFile] then
        return _G.LOCALIZED_CLASS_NAMES_MALE[classFile]
    end
    return classFile or "?"
end

---------------------------------------------------------------------------
-- Sort
---------------------------------------------------------------------------

function Browse.SortListings(entries, sortState, defaultColumn, options)
    options = options or {}
    local key = sortState and sortState.column or defaultColumn or "activity"
    if options.hideLevel and key == "level" then
        key = defaultColumn or "activity"
    end
    if not options.hideLevel and key == "memberCount" then
        key = defaultColumn or "activity"
    end
    if key == "distance" and options.playersOnly ~= true then
        key = defaultColumn or "activity"
    end
    if not key or #entries < 2 then
        return
    end
    local descending = sortState and sortState.column == key and sortState.descending
    local distances
    if key == "distance" then
        distances = {}
        for _, entry in ipairs(entries) do
            distances[entry] = Proximity.SortKey(entry)
        end
    end
    sort(entries, function(a, b)
        local av, bv
        if distances then
            av, bv = distances[a], distances[b]
        else
            av, bv = a[key], b[key]
        end
        if av == bv then
            if key == "role" then
                local ac = a.class or (a.leader and a.leader.class)
                local bc = b.class or (b.leader and b.leader.class)
                if ac and bc then
                    local cmp = Browse.CompareUTF8(ac, bc)
                    if cmp ~= 0 then
                        return cmp < 0
                    end
                elseif ac ~= bc then
                    return ac ~= nil
                end
            end
            return (a.order or 0) < (b.order or 0)
        end
        if av == nil then
            return false
        end
        if bv == nil then
            return true
        end
        local cmp = key == "activity" and Browse.CompareUTF8(av, bv) or (av - bv)
        if cmp == 0 then
            return (a.order or 0) < (b.order or 0)
        end
        if descending then
            return cmp > 0
        end
        return cmp < 0
    end)
end

function H.ToggleSort(kind, column)
    local char = Browse.CharSettings()
    local store = kind == "group" and char.listingSort.group or char.listingSort.player
    if store.column ~= column then
        store.column = column
        store.descending = false
    elseif not store.descending then
        store.descending = true
    else
        store.column = nil
        store.descending = nil
    end
    Browse.Refresh()
end

function Browse.UpdateSortIndicators(pane)
    local kind = pane.kind
    local char = Browse.CharSettings()
    local store = kind == "group" and char.listingSort.group or char.listingSort.player
    for _, btn in ipairs(pane.sortButtons or {}) do
        local active = store.column == btn.sortKey
        if btn.chevron then
            btn.chevron:SetShown(active)
            if active then
                btn.chevron:SetDescending(store.descending == true)
            end
        end
    end
end

---------------------------------------------------------------------------
-- Finder size & side-panel docking
---------------------------------------------------------------------------

function H.PersistDefaultSize(char)
    if not char.browseWidth then
        char.browseWidth = DEFAULT_W
    end
    if not char.browseHeight then
        char.browseHeight = DEFAULT_H
    end
end

function H.CaptureStockSize(finder)
    if stockWidth or not finder then
        return
    end
    local w, h = finder:GetSize()
    w, h = Fn.Num(w), Fn.Num(h)
    if w and h and w > 100 and h > 100 and w < 700 then
        stockWidth, stockHeight = floor(w + 0.5), floor(h + 0.5)
    end
end

function H.FinderSizeLimits(finder)
    local ui = _G.UIParent
    if not finder or not ui then
        return MAX_W, MAX_H
    end
    local right, bottom = Fn.Num(ui:GetRight()), Fn.Num(ui:GetBottom())
    local top = Fn.Num(finder:GetTop())
    local left = max(20, Fn.Num(finder:GetLeft()) or 20)
    local uScale = Fn.Num(ui:GetEffectiveScale()) or 1
    local fScale = Fn.Num(finder:GetEffectiveScale()) or 1
    local ratio = fScale > 0 and (uScale / fScale) or 1
    local maxW = right and floor(right * ratio - left - 44) or MAX_W
    local maxH = (top and bottom) and floor(top - bottom * ratio - 16) or MAX_H
    return max(MIN_W, min(MAX_W, maxW)), max(MIN_H, min(MAX_H, maxH))
end

function H.IsListingOrCategoryHome()
    local listing = listingFrame or _G.LFGListingFrame
    if listing and listing:IsShown() then
        return true
    end
    local who = _G.LFGWhoListFrame
    if who and who:IsShown() then
        return true
    end
    local finder = parentFrame or _G.LFGParentFrame
    if finder then
        local tabIdx = (type(finder.GetTab) == "function" and Fn.Num(finder:GetTab())) or Fn.Num(finder.selectedTab)
        if tabIdx and tabIdx ~= (_G.LFGPARENT_BROWSING_TAB_INDEX or 2) then
            return true
        end
    end
    return false
end

function H.IsBrowsePageActive()
    local finder = parentFrame or _G.LFGParentFrame
    if finder and not finder:IsShown() then
        return false
    end
    local browse = browseHost or _G.LFGBrowseFrame
    if not browse or not browse:IsShown() then
        return false
    end
    if H.IsListingOrCategoryHome() then
        return false
    end
    return true
end

function H.GetSidePlacement(finder, width, wantedW, minW)
    local ui = _G.UIParent
    local left = Fn.Num(finder:GetLeft())
    local sLeft = ui and Fn.Num(ui:GetLeft())
    local sRight = ui and Fn.Num(ui:GetRight())
    if not left or not sLeft or not sRight then
        return false, wantedW
    end
    local uScale = Fn.Num(ui:GetEffectiveScale()) or 1
    local fScale = Fn.Num(finder:GetEffectiveScale()) or 1
    local ratio = fScale > 0 and (uScale / fScale) or 1
    local leftRoom = left - sLeft * ratio - DETAIL_SIDE_GAP
    local rightRoom = sRight * ratio - left - DETAIL_TAB_GAP - width
    local onLeft = rightRoom < minW and leftRoom > rightRoom
    local room = onLeft and leftRoom or rightRoom
    return onLeft, max(minW, min(wantedW, floor(room)))
end

function H.GetWhispersBelowHeight(finder, height)
    local ui = _G.UIParent
    local top = Fn.Num(finder:GetTop())
    local sBottom = ui and Fn.Num(ui:GetBottom())
    if not top or not sBottom then
        return nil
    end
    local uScale = Fn.Num(ui:GetEffectiveScale()) or 1
    local fScale = Fn.Num(finder:GetEffectiveScale()) or 1
    local ratio = fScale > 0 and (uScale / fScale) or 1
    local room = floor(top - sBottom * ratio - WHISPER_GAP - 12) - height
    if room >= WHISPER_MIN_H then
        return min(room, WHISPER_MAX_H)
    end
    return nil
end

function Browse.SyncSidePanels()
    local finder = parentFrame or _G.LFGParentFrame
    local browseOpen = finder and finder:IsVisible() and mainFrame and mainFrame:IsVisible()
    local details = ns.Details
    local whispers = ns.Whispers

    local wFrame = whispers and whispers.GetFrame and whispers.GetFrame()
    local showWhispers = browseOpen and Fn.IsFeatureEnabled("whisperList") and wFrame and wFrame:IsShown()

    local dFrame = details and details.GetFrame and details.GetFrame()
    local isDetached = details and details.IsDetached and details.IsDetached()
    local detailsVisible = browseOpen and Fn.IsFeatureEnabled("detailsPanel") and selectedEntry ~= nil
    if details and dFrame and not isDetached then
        if not detailsVisible and dFrame:IsShown() then
            dFrame:Hide()
        elseif detailsVisible and not dFrame:IsShown() then
            dFrame:Show()
        end
    end
    local showDetails = detailsVisible and not isDetached and dFrame and dFrame:IsShown()

    if not browseOpen or not finder or Fn.InCombatLocked() then
        return
    end
    local width, height = finder:GetSize()
    width, height = Fn.Num(width) or DEFAULT_W, Fn.Num(height) or DEFAULT_H

    local belowH = showWhispers and H.GetWhispersBelowHeight(finder, height) or nil
    local sideWhispers = showWhispers and not belowH

    if belowH and wFrame then
        wFrame:SetParent(mainFrame)
        wFrame:ClearAllPoints()
        wFrame:SetPoint("TOPLEFT", finder, "BOTTOMLEFT", 0, -WHISPER_GAP)
        local fitted = whispers.GetFittedHeight and whispers.GetFittedHeight(belowH) or belowH
        wFrame:SetSize(width, max(WHISPER_MIN_H, min(belowH, fitted)))
    end

    if not (sideWhispers or showDetails) then
        return
    end

    local wantedW = sideWhispers and WHISPER_SIDE_W or DETAIL_WIDTH
    local minW = sideWhispers and WHISPER_SIDE_MIN_W or DETAIL_MIN_W
    local onLeft, sideW = H.GetSidePlacement(finder, width, wantedW, minW)
    local side = onLeft and "RIGHT" or "LEFT"
    local edge = onLeft and "LEFT" or "RIGHT"
    local offset = onLeft and -DETAIL_SIDE_GAP or DETAIL_TAB_GAP
    local split = sideWhispers and showDetails

    if sideWhispers and wFrame then
        wFrame:SetParent(mainFrame)
        wFrame:ClearAllPoints()
        wFrame:SetPoint("TOP" .. side, finder, "TOP" .. edge, offset, 0)
        local maxSideH = split and floor(height / 2 - 3) or height
        local fitted = whispers.GetFittedHeight and whispers.GetFittedHeight(maxSideH) or maxSideH
        wFrame:SetSize(sideW, max(WHISPER_MIN_H, min(maxSideH, fitted)))
    end

    if showDetails and dFrame then
        dFrame:SetParent(mainFrame)
        dFrame:ClearAllPoints()
        if split then
            dFrame:SetPoint("TOP" .. side, finder, edge, offset, -3)
        else
            dFrame:SetPoint("TOP" .. side, finder, "TOP" .. edge, offset, 0)
        end
        local infoOnly = details.IsInfoOnly and details.IsInfoOnly()
        local layoutH = split and floor(height / 2 - 3) or height
        if not infoOnly then
            dFrame:SetPoint("BOTTOM" .. side, finder, "BOTTOM" .. edge, offset, 0)
        end
        dFrame:SetWidth(sideW)
        if details.SetLayoutHeight then
            details.SetLayoutHeight(layoutH, true)
        end
    end
end

function H.DeferAfterCombat(key, fn)
    if type(fn) ~= "function" then
        return
    end
    if not Fn.InCombatLocked() then
        pcall(fn)
        return
    end
    local core = _G.XiusCore or _G.XiusUI
    if type(core) == "table" and type(core.UseService) == "function" then
        local ok, cg = pcall(core.UseService, core, "CombatGate")
        if ok and type(cg) == "table" and type(cg.Defer) == "function" then
            cg:Defer(key, fn)
            return
        end
    end
    combatDeferred[key or fn] = fn
    if eventFrame then
        eventFrame:RegisterEvent("PLAYER_REGEN_ENABLED")
    end
end

function H.SyncFinderSize()
    local finder = parentFrame
    if not finder then
        return
    end
    if finder.IsForbidden and finder:IsForbidden() then
        return
    end
    H.CaptureStockSize(finder)
    local wantBrowse = H.IsBrowsePageActive()
    local wantRides = ns.Rides and ns.Rides.IsFinderActive and ns.Rides.IsFinderActive()
    if (wantBrowse or wantRides) and not finder:IsVisible() then
        return
    end
    if Fn.InCombatLocked() then
        H.DeferAfterCombat("XiusLFG_SyncFinderSize", function()
            H.SyncFinderSize()
            H.LayoutPlaystyleFilter()
        end)
        return
    end
    local w, h
    if wantBrowse or wantRides then
        if resizingActive then
            Browse.SyncSidePanels()
            return
        end
        local char = Browse.CharSettings()
        H.PersistDefaultSize(char)
        local maxW, maxH = H.FinderSizeLimits(finder)
        local stockW = stockWidth or 560
        local stockH = stockHeight or 480
        local wantedW = max(MIN_W, min(MAX_W, char.browseWidth or DEFAULT_W))
        local wantedH = max(MIN_H, min(MAX_H, char.browseHeight or DEFAULT_H))
        w = max(stockW, min(wantedW, maxW))
        h = max(stockH, min(wantedH, maxH))
        sizingBrowse = wantBrowse
    else
        w = stockWidth or 384
        h = stockHeight or 480
        sizingBrowse = false
    end
    if not w or not h then
        return
    end
    local cw, ch = finder:GetSize()
    cw, ch = Fn.Num(cw) or 0, Fn.Num(ch) or 0
    if floor(cw + 0.5) ~= floor(w + 0.5) or floor(ch + 0.5) ~= floor(h + 0.5) then
        pcall(finder.SetSize, finder, w, h)
    end
    Browse.SyncSidePanels()
end

function H.DeferSyncFinderSize()
    if _G.C_Timer and type(_G.C_Timer.After) == "function" then
        _G.C_Timer.After(0, H.SyncFinderSize)
    else
        H.SyncFinderSize()
    end
end

function H.PinFinderTopLeft(finder)
    local left, top = Fn.Num(finder:GetLeft()), Fn.Num(finder:GetTop())
    if left and top and _G.UIParent then
        finder:ClearAllPoints()
        finder:SetPoint("TOPLEFT", _G.UIParent, "BOTTOMLEFT", left, top)
    end
end

function H.AttachFinderDragging(finder)
    if not finder or dragHandle then
        return
    end
    local handle = CreateFrame("Frame", nil, finder)
    handle:SetPoint("TOPLEFT", finder, "TOPLEFT", 76, -4)
    handle:SetPoint("TOPRIGHT", finder, "TOPRIGHT", -42, -4)
    handle:SetHeight(24)
    handle:SetFrameLevel((Fn.Num(finder:GetFrameLevel()) or 1) + 15)
    handle:RegisterForDrag("LeftButton")
    handle:EnableMouse(false)

    local ready, moving, pendingStop = false, false, false
    local function Prepare()
        if ready or Fn.InCombatLocked() or (finder.IsForbidden and finder:IsForbidden()) then
            return
        end
        pcall(finder.SetMovable, finder, true)
        pcall(finder.SetClampedToScreen, finder, true)
        ready = true
    end
    local function Stop()
        if not moving then
            return
        end
        if Fn.InCombatLocked() then
            pendingStop = true
            return
        end
        pcall(finder.StopMovingOrSizing, finder)
        moving, pendingStop = false, false
        Browse.SyncSidePanels()
    end

    handle:SetScript("OnDragStart", function(_, button)
        if (button and button ~= "LeftButton") or Fn.InCombatLocked() then
            return
        end
        Prepare()
        if not ready or moving then
            return
        end
        pcall(finder.StartMoving, finder)
        moving = true
    end)
    handle:SetScript("OnDragStop", Stop)
    handle:SetScript("OnHide", Stop)
    local core = _G.XiusCore or _G.XiusUI
    if type(core) == "table" and type(core.RegisterCallback) == "function" then
        core:RegisterCallback("XIUS_COMBAT_ENTER", handle, function()
            handle:EnableMouse(false)
            Stop()
        end)
        core:RegisterCallback("XIUS_COMBAT_LEAVE", handle, function()
            if pendingStop then
                Stop()
            end
            handle:EnableMouse(not Fn.InCombatLocked())
        end)
    else
        handle:RegisterEvent("PLAYER_REGEN_DISABLED")
        handle:RegisterEvent("PLAYER_REGEN_ENABLED")
        handle:SetScript("OnEvent", function(_, event)
            if event == "PLAYER_REGEN_DISABLED" then
                handle:EnableMouse(false)
                Stop()
            else
                if pendingStop then
                    Stop()
                end
                handle:EnableMouse(not Fn.InCombatLocked())
            end
        end)
    end
    handle:EnableMouse(not Fn.InCombatLocked())
    dragHandle = handle
end

function H.AttachResizeHandle(panel, finder)
    if not panel or not finder or resizeHandle then
        return
    end
    local handle = CreateFrame("Frame", nil, panel)
    handle:SetPoint("BOTTOMRIGHT", finder, "BOTTOMRIGHT", 1, -1)
    handle:SetSize(16, 16)
    handle:SetFrameLevel(panel:GetFrameLevel() + 15)
    handle:EnableMouse(false)
    handle:RegisterForDrag("LeftButton")

    local cursorShown = false
    local function ClearCursor()
        if cursorShown then
            _G.SetCursor(nil)
            cursorShown = false
        end
    end
    local function Prepare()
        if resizeReady or Fn.InCombatLocked() or (finder.IsForbidden and finder:IsForbidden()) then
            return
        end
        if finder.GetResizeBounds then
            savedResizeBounds = { pcall(finder.GetResizeBounds, finder) }
            if savedResizeBounds[1] then
                remove(savedResizeBounds, 1)
            else
                savedResizeBounds = nil
            end
        end
        pcall(finder.SetResizable, finder, true)
        resizeReady = true
    end
    local function StopSizing()
        if not resizingActive then
            return false
        end
        if Fn.InCombatLocked() then
            pendingResizeStop = true
            return false
        end
        resizingActive, pendingResizeStop = false, false
        pcall(finder.StopMovingOrSizing, finder)
        if savedResizeBounds and finder.SetResizeBounds then
            pcall(finder.SetResizeBounds, finder, unpack(savedResizeBounds))
        end
        local w, h = finder:GetSize()
        w, h = Fn.Num(w), Fn.Num(h)
        if w and h and w >= MIN_W and h >= MIN_H then
            local char = Browse.CharSettings()
            char.browseWidth = floor(w + 0.5)
            char.browseHeight = floor(h + 0.5)
        end
        return true
    end

    handle:SetScript("OnEnter", function()
        if not Fn.InCombatLocked() then
            _G.SetCursor("UI_RESIZE_CURSOR")
            cursorShown = true
        end
    end)
    handle:SetScript("OnLeave", ClearCursor)
    handle:SetScript("OnHide", function()
        ClearCursor()
        StopSizing()
    end)
    handle:SetScript("OnDragStart", function(_, button)
        if (button and button ~= "LeftButton") or resizingActive or Fn.InCombatLocked()
            or (finder.IsForbidden and finder:IsForbidden()) or not panel:IsVisible() then
            return
        end
        Prepare()
        if not resizeReady then
            return
        end
        local maxW, maxH = H.FinderSizeLimits(finder)
        local minW = max(stockWidth or 560, min(MIN_W, maxW))
        local minH = max(stockHeight or 480, min(MIN_H, maxH))
        if finder.SetResizeBounds then
            pcall(finder.SetResizeBounds, finder, minW, minH, max(minW, maxW), max(minH, maxH))
        end
        H.PinFinderTopLeft(finder)
        resizingActive = true
        pcall(finder.StartSizing, finder, "BOTTOMRIGHT", true)
    end)
    handle:SetScript("OnDragStop", function()
        if StopSizing() then
            H.SyncFinderSize()
        end
    end)
    local core = _G.XiusCore or _G.XiusUI
    if type(core) == "table" and type(core.RegisterCallback) == "function" then
        core:RegisterCallback("XIUS_COMBAT_ENTER", handle, function()
            handle:EnableMouse(false)
            ClearCursor()
            StopSizing()
        end)
        core:RegisterCallback("XIUS_COMBAT_LEAVE", handle, function()
            if pendingResizeReset then
                pendingResizeReset = false
                Browse.ResetSize()
            elseif pendingResizeStop and StopSizing() then
                H.SyncFinderSize()
            end
            handle:EnableMouse(not Fn.InCombatLocked())
        end)
    else
        handle:RegisterEvent("PLAYER_REGEN_DISABLED")
        handle:RegisterEvent("PLAYER_REGEN_ENABLED")
        handle:SetScript("OnEvent", function(_, event)
            if event == "PLAYER_REGEN_DISABLED" then
                handle:EnableMouse(false)
                ClearCursor()
                StopSizing()
            else
                if pendingResizeReset then
                    pendingResizeReset = false
                    Browse.ResetSize()
                elseif pendingResizeStop and StopSizing() then
                    H.SyncFinderSize()
                end
                handle:EnableMouse(not Fn.InCombatLocked())
            end
        end)
    end

    finder:HookScript("OnSizeChanged", function()
        if resizingActive then
            Browse.SyncSidePanels()
        end
    end)
    finder:HookScript("OnShow", function()
        H.DeferSyncFinderSize()
        if Browse.SyncSearchEvents then
            Browse.SyncSearchEvents(true)
        end
    end)
    finder:HookScript("OnHide", function()
        Browse.SyncSidePanels()
        if Browse.SyncSearchEvents then
            Browse.SyncSearchEvents(false)
        end
    end)

    handle:EnableMouse(not Fn.InCombatLocked())
    resizeHandle = handle
    if finder:IsShown() and Browse.SyncSearchEvents then
        Browse.SyncSearchEvents(true)
    end
end

---------------------------------------------------------------------------
-- Rows
---------------------------------------------------------------------------

H.membersByRole = { TANK = {}, HEALER = {}, DAMAGER = {} }
H.roleList, H.rolePool, H.emptyList = {}, {}, {}
function H.BuildGroupRoleList(entry)
    local membersByRole = H.membersByRole
    for _, bucket in pairs(membersByRole) do wipe(bucket) end
    local unreported = entry.numMembers or #(entry.members or {})
    for _, key in ipairs(ROLE_KEYS) do
        local bucket = membersByRole[key]
        if bucket then
            for _, m in ipairs(entry.members or {}) do
                if m.roles and m.roles[key] then
                    insert(bucket, m)
                end
            end
            unreported = unreported - #bucket
        end
    end
    unreported = max(0, unreported)

    local list = wipe(H.roleList)
    local cap = entry.numMembers or 5
    for _, key in ipairs(ROLE_KEYS) do
        local members = membersByRole[key]
        if members then
            local rc = entry.roleCounts and entry.roleCounts[key] or 0
            local extra = min(unreported, max(0, rc - #members))
            unreported = unreported - extra
            local count = min(#members + extra, max(cap, #members + extra) - #list)
            for i = 1, count do
                local m = members[i]
                local index = #list + 1
                local result = H.rolePool[index] or {}
                result.role, result.class = key, m and m.class
                H.rolePool[index], list[index] = result, result
            end
        end
    end
    return list
end

function H.UpdateGroupBadges(row, entry)
    local total = Fn.Num(entry.numMembers)
    local isSummary = total and total > 10
    local list = not isSummary and H.BuildGroupRoleList(entry) or H.emptyList
    local count = isSummary and total or max(total or 0, #list)
    local largeGroup = not isSummary and count > 5

    for i = 1, 5 do
        row.comp[i]:Hide()
    end
    for i = 1, 10 do
        row.largeComp[i]:Hide()
    end
    for i = 1, 3 do
        row.summaryComp[i]:Hide()
    end

    if isSummary then
        row.roleBar:SetSize(3 * 36, 36)
        local counts = entry.roleCounts or {}
        for i, key in ipairs(ROLE_KEYS) do
            local badge = row.summaryComp[i]
            badge:SetRole(key, nil, true)
            local c = Fn.Num(counts[key])
            badge.count:SetText(c and tostring(c) or "—")
            badge:Show()
        end
    elseif largeGroup then
        row.roleBar:SetSize(5 * 18, 34)
        local shown = min(10, #list)
        for i = 1, shown do
            local badge = row.largeComp[i]
            badge:SetRole(list[i].role, list[i].class, true)
            badge:Show()
        end
    else
        row.roleBar:SetSize(5 * 22, 23)
        local shown = min(5, #list)
        for i = 1, shown do
            local badge = row.comp[i]
            badge:SetRole(list[i].role, list[i].class, true)
            badge:Show()
        end
    end
end

function H.UpdatePlayerBadges(row, entry)
    for i = 1, 5 do
        row.comp[i]:Hide()
    end
    for i = 1, 10 do
        row.largeComp[i]:Hide()
    end
    for i = 1, 3 do
        row.summaryComp[i]:Hide()
    end

    row.roleBar:SetSize(3 * 38, 23)
    local roles = entry.roles or (entry.leader and entry.leader.roles) or {}
    local classFile = entry.class or (entry.leader and entry.leader.class)
    for i, key in ipairs(ROLE_KEYS) do
        local badge = row.playerBadges[i]
        if roles[key] then
            badge:SetRole(key, classFile, false)
            badge:Show()
        else
            badge:Hide()
        end
    end
end

function H.UpdateRowAction(row, entry, leader)
    local btn = row.action
    if not btn then
        return
    end
    btn._entry = entry
    btn._leader = leader
    if row.joinIcon then
        row.joinIcon:SetShown(entry.isGroup == true)
    end
    if row.inviteTex then
        row.inviteTex:SetShown(entry.isGroup ~= true)
    end
    local enabled = not (entry.isDelisted or entry.hasSelf or Browse.ChatRestricted())
    btn:SetEnabled(enabled)
    local icon = entry.isGroup and row.joinIcon or row.inviteTex
    if icon then
        icon:SetAlpha(enabled and 1 or 0.35)
    end
    btn:Show()
end

function H.UpdateRow(row, entry, rowIndex, hideGroupLevels, contentWidth)
    row.entry = entry
    if not entry then
        row:Hide()
        return
    end
    row:Show()

    local striped = (rowIndex % 2) == 0
    row.fill:SetColorTexture(C.rowTint[1], C.rowTint[2], C.rowTint[3], striped and 0.055 or 0.022)

    local leader = entry.leader
    local name = Fn.Text(entry.name) or (leader and Fn.Text(leader.name)) or "?"
    local classFile = entry.class or (leader and leader.class)
    local displayName = name .. (entry.hasSelf and " (you)" or "")
    row.name:SetText(displayName)
    if entry.isDelisted then
        row.name:SetTextColor(0.5, 0.5, 0.5)
    else
        row.name:SetTextColor(Style.ClassColorRGB(classFile))
    end

    row.activity:SetText(H.ActivityLabel(entry))

    local noteText = Filters.GetListingNote(entry)
    local hasNote = noteText ~= nil and noteText ~= ""
    row.noteIcon:SetShown(hasNote)
    row.note:SetShown(hasNote)
    row.note:SetText(hasNote and Browse.NoteSnippet(entry) or "")

    local rowH = hasNote and (ROW_BASE_H + ROW_NOTE_EXTRA_H) or ROW_BASE_H
    row:SetHeight(rowH)

    if entry.isGroup then
        local num = hideGroupLevels and entry.memberCount or (entry.level or (leader and leader.level))
        row.level:SetText(num and tostring(num) or "—")
        for i = 1, 3 do
            row.playerBadges[i]:Hide()
        end
        H.UpdateGroupBadges(row, entry)
    else
        row.level:SetText(entry.level and tostring(entry.level) or "—")
        H.UpdatePlayerBadges(row, entry)
    end

    -- Responsive column placement within contentWidth
    local w = max(240, contentWidth or 420)
    local actionW = 28
    local roleBarW = 114
    local levelW = 36
    local rolesX = w - actionW - roleBarW - 6
    local levelX = rolesX - levelW - 4
    local leftW = max(100, levelX - 12)

    row.name:ClearAllPoints()
    row.name:SetPoint("TOPLEFT", 8, -5)
    row.name:SetWidth(leftW)

    row.activity:ClearAllPoints()
    row.activity:SetPoint("TOPLEFT", 8, -24)
    row.activity:SetWidth(max(100, rolesX - 14))

    if hasNote then
        row.noteIcon:ClearAllPoints()
        row.noteIcon:SetPoint("TOPLEFT", 8, -43)
        row.note:ClearAllPoints()
        row.note:SetPoint("TOPLEFT", 28, -42)
        row.note:SetPoint("TOPRIGHT", -8, -42)
    end

    row.level:ClearAllPoints()
    row.level:SetPoint("TOPLEFT", levelX, -13)
    row.level:SetWidth(levelW)

    row.roleBar:ClearAllPoints()
    row.roleBar:SetPoint("LEFT", row, "LEFT", rolesX, hasNote and 6 or 0)

    H.UpdateRowAction(row, entry, leader)

    if type(row.DesaturateHierarchy) == "function" then
        pcall(row.DesaturateHierarchy, row, entry.isDelisted and 1 or 0)
    end
    row:SetAlpha(entry.isDelisted and 0.25 or 1)
end

function H.ShowRowTooltip(row)
    local ent = row and row.entry
    local tt = _G.GameTooltip
    if not ent or not tt then
        return
    end
    tt:SetOwner(row, "ANCHOR_CURSOR_RIGHT")
    if ent.isDelisted then
        tt:SetText("Delisted", 1, 0.2, 0.2)
        tt:Show()
        return
    end
    local leader = ent.leader
    local name = Fn.Text(ent.name) or (leader and Fn.Text(leader.name)) or "?"
    local classFile = ent.class or (leader and leader.class)
    local r, g, b = Style.ClassColorRGB(classFile)
    local lvl = Fn.Num(ent.level) or (leader and Fn.Num(leader.level))
    local heading = lvl and format("%s (Level %d)", name, lvl) or name
    tt:SetText(heading, r, g, b)

    local actText
    if type(ent.activities) == "table" and #ent.activities > 0 then
        actText = table.concat(ent.activities, ", ")
    else
        actText = Fn.Text(ent.activity)
    end
    if actText then
        tt:AddLine(actText, 1, 0.89, 0.66, true)
    end
    if Fn.Text(ent.playstyle) then
        tt:AddLine("Playstyle: " .. ent.playstyle, 0.86, 0.86, 0.86, true)
    end
    local noteText = Filters.GetListingNote(ent)
    if noteText then
        tt:AddLine(noteText, 0.94, 0.83, 0.53, true)
    end

    local area = (leader and Fn.Text(leader.areaName)) or Fn.Text(ent.areaName)
    local prox = Proximity and Proximity.Get and Proximity.Get(area, ent.activityIDs, ent.activities or { ent.activity })
    local pStatus = prox and prox.status or "unknown"
    local pColor = PROXIMITY_COLORS[pStatus] or PROXIMITY_COLORS.unknown
    local pLabel = (prox and Fn.Text(prox.label)) or "Zone distance unknown"
    tt:AddLine(" ")
    tt:AddDoubleLine(area or "Location unknown", pLabel, 0.86, 0.86, 0.86, pColor[1], pColor[2], pColor[3])

    local hasHint = false
    if not ent.hasSelf and Filters.CanHideListing(ent) then
        local mod = Fn.OptionsDB().hideListingModifier
        if mod == "CTRL" then
            tt:AddLine(" ")
            tt:AddLine("Ctrl + click to hide listing", 0.6, 0.6, 0.6)
            hasHint = true
        elseif mod == "ALT" then
            tt:AddLine(" ")
            tt:AddLine("Alt + click to hide listing", 0.6, 0.6, 0.6)
            hasHint = true
        end
    end
    if not hasHint then
        tt:AddLine(" ")
    end
    tt:AddLine("Right-click for more options", 0.6, 0.6, 0.6)
    tt:Show()
end

function H.HideRowTooltip(row)
    if _G.GameTooltip and _G.GameTooltip:IsOwned(row) then
        _G.GameTooltip:Hide()
    end
end

function H.OpenListingWhisper(ent)
    if not ent or Browse.ChatRestricted() then
        return
    end
    local target = Fn.Text(ent.name) or (ent.leader and Fn.Text(ent.leader.name))
    if not target then
        return
    end
    if Fn.IsFeatureEnabled("detailsPanel") and not Fn.OptionsDB().detailsPanelInfoOnly
        and ns.Details and ns.Details.Show then
        selectedEntry = ent
        ns.Details.Show(ent)
        Browse.RefreshSelectionHighlight()
        Browse.SyncSidePanels()
        if ns.Details.FocusReply then
            ns.Details.FocusReply()
        end
    elseif type(_G.ChatFrame_SendTell) == "function" then
        pcall(_G.ChatFrame_SendTell, target)
    end
end

function H.ShowListingContextMenu(row, ent)
    if not ent or not _G.MenuUtil or type(_G.MenuUtil.CreateContextMenu) ~= "function" then
        return
    end
    H.HideRowTooltip(row)
    local target = Fn.Text(ent.name) or (ent.leader and Fn.Text(ent.leader.name))
    local restricted = Browse.ChatRestricted()
    local inCombat = Fn.InCombatLocked()

    _G.MenuUtil.CreateContextMenu(row, function(_, root)
        local reportBtn = root:CreateButton("Report", function()
            if type(_G.LFGBrowseUtil_ReportListing) == "function" and ent.id and ent.name then
                pcall(_G.LFGBrowseUtil_ReportListing, ent.id, ent.name)
            end
        end)
        reportBtn:SetEnabled(not ent.isDelisted and not ent.hasSelf
            and type(_G.LFGBrowseUtil_ReportListing) == "function"
            and ent.id ~= nil and Fn.Text(ent.name) ~= nil)

        local hideBtn = root:CreateButton("Hide Listing", function()
            if Filters.CanHideListing(ent) and Filters.HideListing(ent) then
                Browse.Refresh()
            end
        end)
        hideBtn:SetEnabled(Filters.CanHideListing(ent))

        if not ent.hasSelf and target and ns.GuildIgnore and ns.GuildIgnore.GetPlayerGuild then
            local guild = Fn.Text(ent.guildName) or ns.GuildIgnore.GetPlayerGuild(target)
            if guild then
                local ignoreGuildBtn = root:CreateButton("Ignore Guild (" .. guild .. ")", function()
                    ns.GuildIgnore.Add(guild, "")
                    Browse.Refresh()
                end)
                ignoreGuildBtn:SetEnabled(not ns.GuildIgnore.Get(guild))
            end
        end

        local whisperBtnMenu = root:CreateButton("Whisper", function()
            H.OpenListingWhisper(ent)
        end)
        whisperBtnMenu:SetEnabled(not ent.isDelisted and not restricted and target ~= nil)

        if ent.isGroup == false then
            local inviteBtn = root:CreateButton("Invite", function()
                if target and ns.Requests and ns.Requests.InvitePlayer then
                    ns.Requests.InvitePlayer(target, ent)
                end
            end)
            inviteBtn:SetEnabled(not ent.isDelisted and not ent.hasSelf
                and not restricted and not inCombat and target ~= nil)
        elseif ent.isGroup == true then
            local reqBtn = root:CreateButton("Request to join", function()
                if ns.Requests and ns.Requests.Start then
                    ns.Requests.Start(ent)
                end
            end)
            reqBtn:SetEnabled(not ent.isDelisted and not ent.hasSelf
                and not restricted and not inCombat and target ~= nil)
        end
    end)
end

function H.AcquireRow(scrollContent, rows, index)
    local row = rows[index]
    if row then
        return row
    end
    row = CreateFrame("Button", nil, scrollContent)
    row:SetHeight(ROW_BASE_H)
    row:RegisterForClicks("LeftButtonUp", "RightButtonUp")

    row.fill = row:CreateTexture(nil, "BACKGROUND")
    row.fill:SetAllPoints()

    local hl = row:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(unpack(C.rowHover))

    row.selection = row:CreateTexture(nil, "BACKGROUND", nil, 1)
    row.selection:SetAllPoints()
    row.selection:SetColorTexture(unpack(C.rowSelected))
    row.selection:Hide()

    row.marker = row:CreateTexture(nil, "ARTWORK")
    row.marker:SetPoint("TOPLEFT")
    row.marker:SetPoint("BOTTOMLEFT")
    row.marker:SetWidth(2)
    row.marker:SetColorTexture(unpack(C.rowMarker))
    row.marker:Hide()

    local rule = row:CreateTexture(nil, "BACKGROUND", nil, 2)
    rule:SetPoint("BOTTOMLEFT", 0, 0)
    rule:SetPoint("BOTTOMRIGHT", 0, 0)
    rule:SetHeight(1)
    rule:SetColorTexture(unpack(C.rowRule))

    row:SetScript("OnClick", function(self, button)
        local ent = self.entry
        if not ent then
            return
        end
        if button == "RightButton" then
            H.ShowListingContextMenu(self, ent)
            return
        end
        if button == "LeftButton" and Filters.IsHideListingClick(button) and Filters.CanHideListing(ent) then
            if Filters.HideListing(ent) then
                Browse.Refresh()
            end
            return
        end
        if button == "LeftButton" then
            selectedEntry = ent
            if Fn.IsFeatureEnabled("detailsPanel") and ns.Details and ns.Details.Show then
                ns.Details.Show(ent)
            end
            Browse.RefreshSelectionHighlight()
            Browse.SyncSidePanels()
        end
    end)

    row.name = Style.Label(row, "", "XiusLFGListingRowFont")
    row.name:SetHeight(18)
    row.name:SetJustifyH("LEFT")
    row.name:SetWordWrap(false)
    row.name:SetMaxLines(1)

    row.activity = Style.Label(row, "", "XiusLFGListingActivityFont")
    row.activity:SetHeight(15)
    row.activity:SetJustifyH("LEFT")
    row.activity:SetWordWrap(false)
    row.activity:SetMaxLines(1)
    row.activity:SetTextColor(unpack(C.textActivity))

    row.noteIcon = row:CreateTexture(nil, "ARTWORK")
    row.noteIcon:SetSize(14, 12)
    row.noteIcon:SetTexture("Interface\\FriendsFrame\\UI-FriendsFrame-Note")
    row.noteIcon:SetVertexColor(1, 0.82, 0)
    row.noteIcon:Hide()

    row.note = Style.Label(row, "", "XiusLFGListingActivityFont")
    row.note:SetHeight(15)
    row.note:SetJustifyH("LEFT")
    row.note:SetWordWrap(false)
    row.note:SetMaxLines(1)
    row.note:SetTextColor(unpack(C.textNote))
    row.note:Hide()

    row.level = Style.Label(row, "", "XiusLFGListingRowFont")
    row.level:SetHeight(18)
    row.level:SetJustifyH("CENTER")
    row.level:SetTextColor(unpack(C.textLevel))

    row.roleBar = CreateFrame("Frame", nil, row)
    row.roleBar:SetSize(114, 23)

    row.comp = {}
    for i = 1, 5 do
        local badge = Style.CreateRoleBadge(row.roleBar, 22)
        badge:SetPoint("LEFT", (i - 1) * 22, 0)
        badge:Hide()
        row.comp[i] = badge
    end

    row.largeComp = {}
    for i = 1, 10 do
        local badge = Style.CreateRoleBadge(row.roleBar, 16)
        local col = (i - 1) % 5
        local yOff = i <= 5 and 9 or -9
        badge:SetPoint("LEFT", col * 18, yOff)
        badge:Hide()
        row.largeComp[i] = badge
    end

    row.summaryComp = {}
    for i = 1, 3 do
        local badge = Style.CreateRoleBadge(row.roleBar, 22)
        badge:SetPoint("TOPLEFT", (i - 1) * 36, 0)
        badge.count = Style.Label(badge, "—", "XiusLFGListingActivityFont")
        badge.count:SetPoint("TOP", badge, "BOTTOM", 0, -1)
        badge.count:SetSize(24, 14)
        badge.count:SetJustifyH("CENTER")
        badge.count:SetTextColor(unpack(C.textLevel))
        badge:Hide()
        row.summaryComp[i] = badge
    end

    row.playerBadges = {}
    for i = 1, 3 do
        local badge = Style.CreateRoleBadge(row.roleBar, 22)
        badge:SetPoint("LEFT", (i - 1) * 38, 0)
        badge:Hide()
        row.playerBadges[i] = badge
    end

    local actBtn = CreateFrame("Button", nil, row)
    actBtn:SetSize(19, 19)
    actBtn:SetPoint("RIGHT", -8, 0)
    actBtn:RegisterForClicks("LeftButtonUp")
    actBtn:SetMotionScriptsWhileDisabled(true)
    actBtn:SetScript("OnClick", function(self)
        local ent = self._entry
        if not ent then
            return
        end
        if ent.isGroup then
            if ns.Requests and ns.Requests.Start then
                ns.Requests.Start(ent)
            end
        else
            local ldr = self._leader
            local target = Fn.Text(ent.name) or (ldr and Fn.Text(ldr.name))
            if ns.Requests and ns.Requests.InvitePlayer and target then
                ns.Requests.InvitePlayer(target, ent)
            end
        end
    end)

    row.joinIcon = Style.CreateJoinRequestIcon(actBtn, 16)
    row.joinIcon:Hide()

    row.inviteTex = actBtn:CreateTexture(nil, "ARTWORK")
    row.inviteTex:SetPoint("CENTER")
    row.inviteTex:SetSize(14, 14)
    if Style.HasAtlas("common-button-list-plus") then
        row.inviteTex:SetAtlas("common-button-list-plus", false)
    else
        row.inviteTex:SetTexture("Interface\\Buttons\\UI-PlusButton-Up")
    end
    row.inviteTex:Hide()

    Style.AddContactFeedback(actBtn, row.joinIcon, 19 / 23)
    Style.AddContactFeedback(actBtn, row.inviteTex, 19 / 23)
    H.AttachTooltip(actBtn, function()
        local ent = row.entry
        return (ent and ent.isGroup) and "Request to join" or "Invite"
    end, function()
        local ent = row.entry
        if ent and ent.isGroup then
            return "Send your custom invite whisper to this group."
        end
        return "Invite this player to your group. Also sends your recruitment whisper when enabled in Options."
    end)

    row:SetScript("OnEnter", H.ShowRowTooltip)
    row:SetScript("OnLeave", H.HideRowTooltip)
    row:HookScript("OnHide", H.HideRowTooltip)
    row:HookScript("OnClick", H.HideRowTooltip)

    row.action = actBtn
    rows[index] = row
    return row
end

function H.LayoutRows(pane, entries, hideGroupLevels)
    local scroll = pane.scroll
    local content = pane.content
    local rows = pane.rows
    local contentW = scroll:GetWidth()
    if not contentW or contentW <= 10 then
        contentW = max(240, (pane:GetWidth() or 460) - SCROLL_RESERVE)
    end
    content:SetWidth(contentW)

    local y = 0
    for i, entry in ipairs(entries) do
        local row = H.AcquireRow(content, rows, i)
        H.UpdateRow(row, entry, i, hideGroupLevels, contentW)
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -y)
        row:SetPoint("TOPRIGHT", content, "TOPRIGHT", 0, -y)
        y = y + (row:GetHeight() or ROW_BASE_H)
    end
    for i = #entries + 1, #rows do
        rows[i]:Hide()
    end

    pane.emptyLabel:SetShown(#entries == 0 and not pane.collapsed)
    scroll:UpdateRange(max(1, y), false)
end

---------------------------------------------------------------------------
-- Panes (Groups & Players)
---------------------------------------------------------------------------

function H.ToggleGroupRoleFilter(key, openings)
    local char = Browse.CharSettings()
    if openings then
        char.openings = char.openings or {}
        local nextVal = not char.openings[key] and true or nil
        char.openings[key] = nextVal
        if nextVal and ROLE_EXCLUSIVES[key] and char.roles then
            char.roles[key] = nil
        end
    else
        char.roles = char.roles or {}
        local nextVal = not char.roles[key] and true or nil
        char.roles[key] = nextVal
        if nextVal and ROLE_EXCLUSIVES[key] and char.openings then
            char.openings[key] = nil
        end
    end
    Browse.Refresh()
end

function H.RefreshGroupRoleFilterIcons(pane)
    if not pane or not pane.roleFilterButtons then
        return
    end
    local char = Browse.CharSettings()
    local roles = char.roles or {}
    local openings = char.openings or {}
    for _, btn in ipairs(pane.roleFilterButtons) do
        local active, disabled
        if btn.openings then
            active = openings[btn.roleKey] == true
            disabled = ROLE_EXCLUSIVES[btn.roleKey] and roles[btn.roleKey] == true
        else
            active = roles[btn.roleKey] == true
            disabled = ROLE_EXCLUSIVES[btn.roleKey] and openings[btn.roleKey] == true
        end
        btn:SetFilterState(active and true or nil, disabled)
    end
end

function H.TogglePlayerRoleFilter(key)
    local char = Browse.CharSettings()
    char.playerRoles = char.playerRoles or {}
    char.playerRoles[key] = not char.playerRoles[key] and true or nil
    Browse.Refresh()
end

function H.RefreshPlayerRoleFilterIcons(pane)
    if not pane or not pane.playerRoleFilterButtons then
        return
    end
    local roles = Browse.CharSettings().playerRoles or {}
    for _, btn in ipairs(pane.playerRoleFilterButtons) do
        btn:SetFilterState(roles[btn.roleKey] == true and true or nil, false)
    end
end

function H.BuildGroupSubFilters(bar, pane)
    pane.roleFilterButtons = {}
    local row = CreateFrame("Frame", nil, bar)
    row:SetPoint("CENTER")
    row:SetHeight(32)

    local function MakeRoleGroup(startX, title, isOpenings)
        local lbl = Style.Label(row, title, "XiusLFGHeadingFont")
        lbl:SetPoint("LEFT", row, "LEFT", startX, 0)
        lbl:SetWordWrap(false)
        local x = startX + ceil(lbl:GetUnboundedStringWidth() or 32) + 12
        for _, key in ipairs(ROLE_KEYS) do
            local btn = Style.CreateFilterButton(row, 52, 32, false)
            btn:SetPoint("LEFT", row, "LEFT", x, 0)
            btn.roleKey = key
            btn.openings = isOpenings
            btn.icon = btn:CreateTexture(nil, "ARTWORK")
            btn.icon:SetSize(24, 24)
            btn.icon:SetPoint("CENTER")
            Style.SetRoleGlyph(btn.icon, key, false)
            btn:SetScript("OnClick", function(self)
                if self:IsEnabled() then
                    H.ToggleGroupRoleFilter(key, isOpenings)
                    H.RefreshGroupRoleFilterIcons(pane)
                end
            end)
            local hint = isOpenings
                and "Show groups with an open spot for every selected role. This filters groups only."
                or "Show groups with every selected role. This filters groups only."
            H.AttachTooltip(btn, ROLE_LABELS[key], hint)
            insert(pane.roleFilterButtons, btn)
            x = x + 60
        end
        return x - 8
    end

    local afterHas = MakeRoleGroup(0, "Has", false)
    local totalW = MakeRoleGroup(afterHas + 20, "Needs", true)
    row:SetWidth(totalW)

    bar:SetScript("OnSizeChanged", function(_, width)
        width = width or bar:GetWidth()
        if width and width > 0 and totalW > 0 then
            row:SetScale(min(1, max(1, width - 16) / totalW))
        end
    end)
    H.RefreshGroupRoleFilterIcons(pane)
end

function H.BuildPlayerSubFilters(bar, pane)
    pane.playerRoleFilterButtons = {}
    local row = CreateFrame("Frame", nil, bar)
    row:SetPoint("CENTER")
    row:SetHeight(32)

    local lbl = Style.Label(row, "Filter Role", "XiusLFGHeadingFont")
    lbl:SetPoint("LEFT", row, "LEFT", 0, 0)
    lbl:SetWordWrap(false)
    local x = ceil(lbl:GetUnboundedStringWidth() or 68) + 12

    for _, key in ipairs(ROLE_KEYS) do
        local btn = Style.CreateFilterButton(row, 52, 32, false)
        btn:SetPoint("LEFT", row, "LEFT", x, 0)
        btn.roleKey = key
        btn.icon = btn:CreateTexture(nil, "ARTWORK")
        btn.icon:SetSize(24, 24)
        btn.icon:SetPoint("CENTER")
        Style.SetRoleGlyph(btn.icon, key, false)
        btn:SetScript("OnClick", function(self)
            if self:IsEnabled() then
                H.TogglePlayerRoleFilter(key)
                H.RefreshPlayerRoleFilterIcons(pane)
            end
        end)
        H.AttachTooltip(btn, ROLE_LABELS[key], "Show players queued for any selected role. This filters players only.")
        insert(pane.playerRoleFilterButtons, btn)
        x = x + 60
    end

    local totalW = x - 8
    row:SetWidth(totalW)

    bar:SetScript("OnSizeChanged", function(_, width)
        width = width or bar:GetWidth()
        if width and width > 0 and totalW > 0 then
            row:SetScale(min(1, max(1, width - 16) / totalW))
        end
    end)
    H.RefreshPlayerRoleFilterIcons(pane)
end

function H.MakeSortHeader(parent, kind, key, labelText, width, hint)
    local btn = CreateFrame("Button", nil, parent)
    btn:SetSize(width, 22)
    btn.sortKey = key

    local lbl = Style.Label(btn, labelText, "XiusLFGHeadingFont")
    lbl:SetPoint("LEFT", 0, 0)
    lbl:SetJustifyH("LEFT")
    lbl:SetJustifyV("MIDDLE")
    lbl:SetWordWrap(false)
    lbl:SetTextColor(1, 0.82, 0)
    btn.label = lbl

    local chevron = Style.CreateSortChevron(btn)
    chevron:SetPoint("LEFT", lbl, "RIGHT", 3, 0)
    btn.chevron = chevron

    btn:SetScript("OnClick", function()
        H.ToggleSort(kind, key)
    end)
    Style.HighlightTextOnHover(btn, lbl, _G.NORMAL_FONT_COLOR)
    H.AttachTooltip(btn, labelText, hint)
    return btn
end

function H.CreateScrollPane(parent, kind)
    local pane = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    Fn.GuardBackdrop(pane)
    pane.kind = kind
    pane.collapsed = false
    pane.rows = {}

    local paneFill = pane:CreateTexture(nil, "BACKGROUND")
    paneFill:SetPoint("TOPLEFT", 2, -2)
    paneFill:SetPoint("BOTTOMRIGHT", -2, 2)
    paneFill:SetColorTexture(unpack(C.paneBg))
    pane:SetBackdrop({
        edgeFile = C.panelBorderTexture,
        edgeSize = 10,
    })
    pane:SetBackdropBorderColor(unpack(C.paneBorder))

    local header = CreateFrame("Button", nil, pane)
    header:SetPoint("TOPLEFT", 2, -2)
    header:SetPoint("TOPRIGHT", -2, -2)
    header:SetHeight(HEADER_H)
    pane.header = header

    local headerFill = header:CreateTexture(nil, "BACKGROUND")
    headerFill:SetAllPoints()
    if Style.HasAtlas("common-button-list-collapseExpand") then
        headerFill:SetAtlas("common-button-list-collapseExpand", false)
        headerFill:SetVertexColor(unpack(C.paneHeaderTint))
    else
        Style.SetGradient(headerFill, "VERTICAL", 0.16, 0.13, 0.095, 1, 0.22, 0.18, 0.13, 1)
    end

    local title = Style.Label(header, "", "XiusLFGListingHeadingFont")
    title:SetPoint("TOPLEFT", 8, -4)
    title:SetHeight(22)
    title:SetJustifyH("LEFT")
    title:SetWordWrap(false)
    title:SetMaxLines(1)
    pane.title = title

    local collapseIcon = header:CreateTexture(nil, "ARTWORK")
    if Style.HasAtlas("common-button-list-minus") then
        collapseIcon:SetAtlas("common-button-list-minus", true)
    else
        collapseIcon:SetSize(14, 14)
        collapseIcon:SetTexture("Interface\\Buttons\\UI-MinusButton-Up")
    end
    collapseIcon:SetPoint("RIGHT", header, "RIGHT", -10, 0)

    local expandIcon = header:CreateTexture(nil, "ARTWORK")
    if Style.HasAtlas("common-button-list-plus") then
        expandIcon:SetAtlas("common-button-list-plus", true)
    else
        expandIcon:SetSize(14, 14)
        expandIcon:SetTexture("Interface\\Buttons\\UI-PlusButton-Up")
    end
    expandIcon:SetPoint("CENTER", collapseIcon, "CENTER")
    expandIcon:Hide()

    header:SetScript("OnEnter", function()
        title:SetTextColor(1, 0.93, 0.76)
    end)
    header:SetScript("OnLeave", function()
        title:SetTextColor(0.95, 0.77, 0.44)
    end)

    pane.sortButtons = {}
    local sortCols = kind == "group"
        and {
            { key = "activity", label = "Activity", width = 60, hint = "Sort by the activity shown in each listing." },
            { key = "level", label = "Level", width = 48, hint = "Sort by the group leader's level." },
            { key = "memberCount", label = "Size", width = 44, hint = "Sort by current group member count." },
        }
        or {
            { key = "activity", label = "Activity", width = 60, hint = "Sort by the activity shown in each listing." },
            { key = "distance", label = "Distance", width = 68, hint = "Sort by distance to the activity, nearest first." },
            { key = "role", label = "Role", width = 44, hint = "Sort players by role, then by class." },
            { key = "level", label = "Level", width = 48, hint = "Sort by the player's level." },
        }

    for _, spec in ipairs(sortCols) do
        local btn = H.MakeSortHeader(header, kind, spec.key, spec.label, spec.width, spec.hint)
        insert(pane.sortButtons, btn)
        pane["sort_" .. spec.key] = btn
    end

    local function PositionSortHeaders(hideGroupLevels)
        local rightEdge = -32
        local rightUsed = 32
        local prev
        for _, btn in ipairs(pane.sortButtons) do
            local show = true
            local isLeftCluster = kind == "player" and btn.sortKey == "distance"
            if kind == "group" then
                if btn.sortKey == "level" and hideGroupLevels then
                    show = false
                elseif btn.sortKey == "memberCount" and not hideGroupLevels then
                    show = false
                end
            end
            btn:SetShown(show)
            if show and not isLeftCluster then
                btn:ClearAllPoints()
                if not prev then
                    btn:SetPoint("RIGHT", header, "RIGHT", rightEdge, 0)
                else
                    btn:SetPoint("RIGHT", prev, "LEFT", -8, 0)
                end
                rightUsed = rightUsed + (btn:GetWidth() or 48) + 8
                prev = btn
            end
        end

        title:ClearAllPoints()
        title:SetPoint("TOPLEFT", 8, -4)
        if kind == "player" and pane.sort_distance then
            local distBtn = pane.sort_distance
            local headerW = Fn.Num(header:GetWidth()) or 460
            local naturalW = max(40, ceil(title:GetUnboundedStringWidth() or 76))
            local maxTitleW = max(40, headerW - 8 - rightUsed - 12 - (distBtn:GetWidth() or 68) - 8)
            title:SetWidth(min(naturalW, maxTitleW))
            distBtn:ClearAllPoints()
            distBtn:SetPoint("LEFT", title, "RIGHT", 12, 0)
            distBtn:Show()
        else
            title:SetWidth(0)
            if prev then
                title:SetPoint("RIGHT", prev, "LEFT", -8, 0)
            else
                title:SetPoint("RIGHT", header, "RIGHT", rightEdge, 0)
            end
        end
    end

    local subFilter = CreateFrame("Frame", nil, pane)
    subFilter:SetPoint("TOPLEFT", header, "BOTTOMLEFT")
    subFilter:SetPoint("TOPRIGHT", header, "BOTTOMRIGHT")
    subFilter:SetHeight(SUBFILTER_H)
    local sfFill = subFilter:CreateTexture(nil, "BACKGROUND")
    sfFill:SetAllPoints()
    sfFill:SetColorTexture(unpack(C.subFilterBg))
    local sfRule = subFilter:CreateTexture(nil, "BORDER")
    sfRule:SetPoint("BOTTOMLEFT")
    sfRule:SetPoint("BOTTOMRIGHT")
    sfRule:SetHeight(1)
    sfRule:SetColorTexture(unpack(C.subFilterRule))
    pane.subFilter = subFilter

    if kind == "group" then
        H.BuildGroupSubFilters(subFilter, pane)
    else
        H.BuildPlayerSubFilters(subFilter, pane)
    end

    local scroll, content, slider = Style.CreateMinimalScroll(pane, {
        width = SCROLL_W,
        gap = SCROLL_GAP,
        wheelStep = 64,
        wheelSpeed = 22,
    })
    scroll:SetPoint("TOPLEFT", subFilter, "BOTTOMLEFT", 0, -2)
    scroll:SetPoint("BOTTOMRIGHT", pane, "BOTTOMRIGHT", -SCROLL_RESERVE - 2, 2)
    pane.scroll = scroll
    pane.content = content
    pane.slider = slider

    local empty = Style.Label(scroll, "No listings", "XiusLFGTextFont")
    empty:SetPoint("TOP", scroll, "TOP", 0, -14)
    empty:SetTextColor(unpack(C.textMuted))
    empty:SetJustifyH("CENTER")
    pane.emptyLabel = empty

    header:SetScript("OnClick", function()
        pane.collapsed = not pane.collapsed
        collapseIcon:SetShown(not pane.collapsed)
        expandIcon:SetShown(pane.collapsed)
        subFilter:SetShown(not pane.collapsed)
        scroll:SetShown(not pane.collapsed)
        if pane.collapsed then
            slider:Hide()
            empty:Hide()
        else
            Browse.Refresh()
        end
    end)

    pane:SetScript("OnSizeChanged", function()
        PositionSortHeaders(pane.lastHideGroupLevels)
        if pane.lastEntries and not pane.collapsed then
            H.LayoutRows(pane, pane.lastEntries, pane.lastHideGroupLevels)
        end
    end)

    pane.SetListings = function(_, entries, hiddenCount, hideGroupLevels)
        pane.lastEntries = entries
        pane.lastHideGroupLevels = hideGroupLevels
        local label = kind == "group" and "Groups" or "Players"
        local text = format("%s (%d)", label, #entries)
        if hiddenCount and hiddenCount > 0 then
            text = text .. format("  |cffff4040%d hidden|r", hiddenCount)
        end
        title:SetText(text)
        PositionSortHeaders(hideGroupLevels)
        Browse.UpdateSortIndicators(pane)
        if not pane.collapsed then
            H.LayoutRows(pane, entries, hideGroupLevels)
        end
    end

    return pane
end

function Browse.RefreshSelectionHighlight()
    local function Tint(pane)
        if not pane then
            return
        end
        for _, row in ipairs(pane.rows or {}) do
            local sel = row.entry and selectedEntry and row.entry.id == selectedEntry.id
                and row.entry.isGroup == selectedEntry.isGroup
            row.selection:SetShown(sel and true or false)
            row.marker:SetShown(sel and true or false)
        end
    end
    Tint(groupsPane)
    Tint(playersPane)
end

---------------------------------------------------------------------------
-- Filters UI
---------------------------------------------------------------------------

function H.CycleClassFilter(classFile)
    local char = Browse.CharSettings()
    char.classFilters = char.classFilters or {}
    local state = char.classFilters[classFile]
    if state == nil then
        char.classFilters[classFile] = true
    elseif state == true then
        char.classFilters[classFile] = false
    else
        char.classFilters[classFile] = nil
    end
    Browse.UpdateClassButtons()
    Browse.Refresh()
end

function Browse.UpdateClassButtons()
    local char = Browse.CharSettings()
    for classFile, btn in pairs(classButtons) do
        local state = char.classFilters and char.classFilters[classFile]
        btn:SetFilterState(state, false)
    end
end

function H.EnsurePlaystyles(char)
    if type(char.playstyles) ~= "table" or next(char.playstyles) == nil then
        char.playstyles = Filters.NormalizePlaystyles(nil)
    end
    return char.playstyles
end

function H.UpdateClearButton()
    if not clearBtn then
        return
    end
    local char = Browse.CharSettings()
    local playstyles = H.EnsurePlaystyles(char)
    local hasFilters = (char.minLevel ~= nil)
        or (char.maxLevel ~= nil)
        or (next(char.roles or {}) ~= nil)
        or (next(char.openings or {}) ~= nil)
        or (next(char.classFilters or {}) ~= nil)
        or (next(char.playerRoles or {}) ~= nil)
        or (not Filters.AllPlaystylesSelected(playstyles))
        or (Filters.GetHiddenListingCount() > 0)
    clearBtn:SetShown(hasFilters)
    if filterTray and filterTray.Relayout then
        filterTray:Relayout(filterTray:GetWidth())
    end
end

function H.UpdatePlaystyleText()
    if not playstyleDropDown then
        return
    end
    local char = Browse.CharSettings()
    local styles = H.EnsurePlaystyles(char)
    local list = Filters.GetPlaystyles()
    local count, single = 0, nil
    for _, style in ipairs(list) do
        if Filters.IsPlaystyleSelected(styles, style.id) then
            count = count + 1
            single = style.label
        end
    end
    local text = "All playstyles"
    if count == 0 then
        text = "No playstyles"
    elseif count == 1 and single then
        text = single
    elseif count < #list then
        text = format("Playstyles (%d)", count)
    end
    if type(playstyleDropDown.OverrideText) == "function" then
        playstyleDropDown:OverrideText(text)
    elseif _G.UIDropDownMenu_SetText then
        _G.UIDropDownMenu_SetText(playstyleDropDown, text)
    end
end

function H.ClearFilters()
    local char = Browse.CharSettings()
    char.classFilters = {}
    char.roles = {}
    char.openings = {}
    char.playerRoles = {}
    char.minLevel = nil
    char.maxLevel = nil
    char.playstyles = Filters.NormalizePlaystyles(nil)
    Filters.ClearHiddenListings()
    if minLevelEdit then
        minLevelEdit:SetText("")
    end
    if maxLevelEdit then
        maxLevelEdit:SetText("")
    end
    if playersPane then
        H.RefreshPlayerRoleFilterIcons(playersPane)
    end
    H.UpdatePlaystyleText()
    Browse.UpdateClassButtons()
    if groupsPane then
        H.RefreshGroupRoleFilterIcons(groupsPane)
    end
    H.UpdateClearButton()
    Browse.Refresh()
end

function H.SaveLevels()
    local char = Browse.CharSettings()
    local minVal = tonumber(minLevelEdit and minLevelEdit:GetText() or "")
    local maxVal = tonumber(maxLevelEdit and maxLevelEdit:GetText() or "")
    char.minLevel = (minVal and minVal > 0) and minVal or nil
    char.maxLevel = (maxVal and maxVal > 0) and maxVal or nil
    Browse.Refresh()
end

function H.LayoutPlaystyleFilter()
    if not playstyleDropDown or not mainFrame then
        return
    end
    local panelW = Fn.Num(mainFrame:GetWidth()) or 0
    if panelW > 0 and panelW < 560 then
        playstyleDropDown:Hide()
        if Fn.InCombatLocked() then
            H.DeferAfterCombat("XiusLFG_LayoutPlaystyle", H.LayoutPlaystyleFilter)
        end
        return
    end
    if Fn.InCombatLocked() then
        H.DeferAfterCombat("XiusLFG_LayoutPlaystyle", H.LayoutPlaystyleFilter)
        return
    end
    playstyleDropDown:Show()
    local browse = browseHost
    local activity = browse and browse.ActivityDropdown
    local refresh = browse and browse.RefreshButton
    local optionsBtn = browse and browse.OptionsButton
    if not (activity and refresh) then
        return
    end
    if not refreshBtnOrigPoints then
        refreshBtnOrigPoints = {}
        for i = 1, refresh:GetNumPoints() do
            refreshBtnOrigPoints[i] = { refresh:GetPoint(i) }
        end
    end
    local actH = Fn.Num(activity:GetHeight())
    local actScale = Fn.Num(activity:GetScale())
    if actH then
        playstyleDropDown:SetHeight(actH)
    end
    if actScale and actScale > 0 then
        playstyleDropDown:SetScale(actScale)
    end
    local left = Fn.Num(activity:GetRight())
    local right = optionsBtn and Fn.Num(optionsBtn:GetLeft())
    local refW = Fn.Num(refresh:GetWidth()) or 24
    local avail = left and right and (right - left - 2 * SEARCH_CONTROL_GAP - 9 - refW)
    playstyleDropDown:SetWidth(avail and max(100, min(150, floor(avail))) or 150)

    if mainFrame:IsVisible() then
        refresh:ClearAllPoints()
        refresh:SetPoint("LEFT", playstyleDropDown, "RIGHT", 9, 0)
        refreshBtnMoved = true
    elseif refreshBtnMoved and refreshBtnOrigPoints then
        refreshBtnMoved = false
        refresh:ClearAllPoints()
        for _, pt in ipairs(refreshBtnOrigPoints) do
            refresh:SetPoint(unpack(pt))
        end
    end
end

function H.BuildPlaystyleDropdown(parent)
    local browse = browseHost
    local activity = browse and browse.ActivityDropdown
    local ok, dd = pcall(CreateFrame, "DropdownButton", nil, parent, "WowStyle1DropdownTemplate")
    if ok and dd and type(dd.SetupMenu) == "function" then
        playstyleDropDown = dd
        if activity then
            dd:SetPoint("LEFT", activity, "RIGHT", SEARCH_CONTROL_GAP, 0)
            dd:SetSize(150, activity:GetHeight())
            dd:SetScale(activity:GetScale())
            if dd.Text and activity.Text then
                dd.Text:SetFontObject(activity.Text:GetFontObject())
                dd.Text:SetJustifyH("LEFT")
                dd.Text:SetJustifyV("MIDDLE")
            end
        else
            dd:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -12, -8)
            dd:SetSize(140, 24)
        end
        if dd.Text then
            Style.HighlightTextOnHover(dd, dd.Text, _G.NORMAL_FONT_COLOR)
        end
        dd:SetupMenu(function(_, menu)
            local char = Browse.CharSettings()
            H.EnsurePlaystyles(char)
            local styles = Filters.GetPlaystyles()
            menu:CreateTitle("Playstyle")
            local allBtn = menu:CreateCheckbox("All playstyles", function()
                return Filters.AllPlaystylesSelected(char.playstyles)
            end, function()
                local nextVal = not Filters.AllPlaystylesSelected(char.playstyles)
                char.playstyles = {}
                for _, style in ipairs(styles) do
                    char.playstyles[style.id] = nextVal
                end
                H.UpdatePlaystyleText()
                Browse.Refresh()
            end)
            if allBtn.SetResponse and _G.MenuResponse then
                allBtn:SetResponse(_G.MenuResponse.Refresh)
            end
            menu:CreateDivider()
            for _, style in ipairs(styles) do
                local cb = menu:CreateCheckbox(style.label, function(id)
                    return Filters.IsPlaystyleSelected(char.playstyles, id)
                end, function(id)
                    char.playstyles[id] = not Filters.IsPlaystyleSelected(char.playstyles, id)
                    H.UpdatePlaystyleText()
                    Browse.Refresh()
                end, style.id)
                if cb.SetResponse and _G.MenuResponse then
                    cb:SetResponse(_G.MenuResponse.Refresh)
                end
            end
        end)
        H.AttachTooltip(dd, "Playstyle", "Show groups and players matching any selected playstyle.")
        dd:HookScript("OnHide", function()
            if refreshBtnMoved and refreshBtnOrigPoints and browseHost and browseHost.RefreshButton and not Fn.InCombatLocked() then
                refreshBtnMoved = false
                browseHost.RefreshButton:ClearAllPoints()
                for _, pt in ipairs(refreshBtnOrigPoints) do
                    browseHost.RefreshButton:SetPoint(unpack(pt))
                end
            end
        end)
        H.UpdatePlaystyleText()
    else
        if dd and dd.Hide then
            dd:Hide()
        end
        playstyleDropDown = CreateFrame("Frame", "XiusLFGPlaystyleDropDown", parent, "UIDropDownMenuTemplate")
        playstyleDropDown:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -12, -4)
        _G.UIDropDownMenu_SetWidth(playstyleDropDown, 130)
        _G.UIDropDownMenu_Initialize(playstyleDropDown, function(_, level)
            if level ~= 1 then
                return
            end
            local char = Browse.CharSettings()
            H.EnsurePlaystyles(char)
            local info = _G.UIDropDownMenu_CreateInfo()
            info.text = "All playstyles"
            info.func = function()
                char.playstyles = Filters.NormalizePlaystyles(nil)
                H.UpdatePlaystyleText()
                Browse.Refresh()
            end
            _G.UIDropDownMenu_AddButton(info)
            for _, style in ipairs(Filters.GetPlaystyles()) do
                info = _G.UIDropDownMenu_CreateInfo()
                info.text = style.label
                info.checked = char.playstyles[style.id] == true
                info.keepShownOnClick = true
                info.isNotRadio = true
                info.func = function(_, _, _, checked)
                    char.playstyles[style.id] = checked and true or false
                    H.UpdatePlaystyleText()
                    Browse.Refresh()
                end
                _G.UIDropDownMenu_AddButton(info)
            end
        end)
        H.UpdatePlaystyleText()
    end
end

function H.MakeLevelEditBox(parent, key, hint)
    local box = CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
    box:SetSize(42, 31)
    box:SetFontObject(_G.XiusLFGTextFont or _G.GameFontHighlight)
    box:SetAutoFocus(false)
    box:SetNumeric(true)
    box:SetMaxLetters(3)
    box:SetTextInsets(4, 4, 0, 0)
    box:SetJustifyH("CENTER")
    box:SetScript("OnTextChanged", function(self, byUser)
        if byUser then
            local val = self:GetNumber()
            Browse.CharSettings()[key] = val > 0 and val or nil
            Browse.Refresh()
        end
    end)
    box:SetScript("OnEnterPressed", function(self)
        self:ClearFocus()
        H.SaveLevels()
    end)
    box:SetScript("OnEscapePressed", function(self)
        self:ClearFocus()
    end)
    box:SetScript("OnEditFocusLost", H.SaveLevels)
    H.AttachTooltip(box, hint, "Leave blank for no limit.")
    return box
end

function H.LayoutLevelRow(avail)
    if not levelRow then
        return
    end
    local lbl = levelRow.label
    lbl:SetText("Level range")
    local fullW = ceil(lbl:GetUnboundedStringWidth() or 70) + 130
    local compact = not avail or avail < fullW
    local labelGap, fieldGap, sepInset = 14, 32, 10
    if compact then
        lbl:SetText("Level")
        labelGap, fieldGap, sepInset = 10, 16, 4
    end
    levelRow:SetWidth(ceil(lbl:GetUnboundedStringWidth() or 40) + labelGap + 84 + fieldGap)
    minLevelEdit:ClearAllPoints()
    minLevelEdit:SetPoint("LEFT", lbl, "RIGHT", labelGap, 0)
    maxLevelEdit:ClearAllPoints()
    maxLevelEdit:SetPoint("LEFT", minLevelEdit, "RIGHT", fieldGap, 0)
    levelRow.separator:ClearAllPoints()
    levelRow.separator:SetPoint("LEFT", minLevelEdit, "RIGHT", sepInset, 0)
    levelRow.separator:SetPoint("RIGHT", maxLevelEdit, "LEFT", -sepInset, 0)
end

function H.BuildFilterTray(parent)
    local tray = CreateFrame("Frame", nil, parent)
    tray:SetPoint("TOPLEFT", 8, -4)
    tray:SetPoint("TOPRIGHT", -8, -4)
    tray:SetHeight(50)
    filterTray = tray

    local rule = tray:CreateTexture(nil, "BORDER")
    rule:SetPoint("BOTTOMLEFT", 0, 0)
    rule:SetPoint("BOTTOMRIGHT", 0, 0)
    rule:SetHeight(1)
    rule:SetColorTexture(unpack(C.headerRule))

    local recess = tray:CreateTexture(nil, "BORDER")
    recess:SetPoint("TOPLEFT", rule, "BOTTOMLEFT", 0, 0)
    recess:SetPoint("TOPRIGHT", rule, "BOTTOMRIGHT", 0, 0)
    recess:SetHeight(1)
    recess:SetColorTexture(0, 0, 0, 0.70)

    clearBtn = Style.CreateDarkButton(tray, "Clear filters", "XiusLFGHeadingFont")
    clearBtn:SetSize(101, 24)
    clearBtn:SetScript("OnClick", H.ClearFilters)
    clearBtn:Hide()

    levelRow = CreateFrame("Frame", nil, tray)
    levelRow:SetHeight(31)
    local lvlLbl = Style.Label(levelRow, "Level range", "XiusLFGTextFont")
    lvlLbl:SetPoint("LEFT", levelRow, "LEFT", 0, 0)
    levelRow.label = lvlLbl

    minLevelEdit = H.MakeLevelEditBox(levelRow, "minLevel", "Minimum level")
    maxLevelEdit = H.MakeLevelEditBox(levelRow, "maxLevel", "Maximum level")
    local sep = levelRow:CreateTexture(nil, "ARTWORK")
    sep:SetHeight(1)
    sep:SetColorTexture(0.95, 0.92, 0.85, 0.85)
    levelRow.separator = sep

    local classBar = CreateFrame("Frame", nil, tray)
    local classLabel = Style.Label(classBar, "Class Filter", "XiusLFGHeadingFont")
    classLabel:SetPoint("LEFT")

    local btnSize, gap = 34, 4
    local stride = btnSize + gap
    for _, classFile in ipairs(Filters.CLASS_ORDER) do
        local btn = Style.CreateFilterButton(classBar, btnSize, btnSize, true)
        btn.icon = btn:CreateTexture(nil, "ARTWORK")
        btn.icon:SetSize(28, 28)
        btn.icon:SetPoint("CENTER")
        Style.SetClassIcon(btn.icon, classFile)
        btn:SetScript("OnClick", function()
            H.CycleClassFilter(classFile)
        end)
        local cName = H.ClassDisplayName(classFile)
        H.AttachTooltip(btn, cName, function()
            local state = (Browse.CharSettings().classFilters or {})[classFile]
            if state == true then
                return format("Displaying %ss", cName)
            elseif state == false then
                return format("Hiding %ss", cName)
            end
            return format("No filter for %ss", cName)
        end)
        classButtons[classFile] = btn
    end

    local function LayoutTray(_, width)
        width = Fn.Num(width or tray:GetWidth())
        if not width or width <= 0 then
            return
        end
        local headingW = ceil(classLabel:GetUnboundedStringWidth() or 70) + 12
        local fullClassW = headingW + #Filters.CLASS_ORDER * stride - gap
        local clearShown = clearBtn:IsShown()

        if width < 660 then
            local btnScale = min(1, max(0.55, (width - 20) / fullClassW))
            classBar:SetScale(btnScale)
            classBar:SetSize(fullClassW, btnSize)
            classBar:ClearAllPoints()
            classBar:SetPoint("TOPLEFT", tray, "TOPLEFT", 10, -8)

            for idx, classFile in ipairs(Filters.CLASS_ORDER) do
                local btn = classButtons[classFile]
                btn:ClearAllPoints()
                btn:SetPoint("TOPLEFT", headingW + (idx - 1) * stride, 0)
            end

            local classRowH = ceil(btnSize * btnScale)
            local row2Y = -(classRowH + 14)
            local levelAvail = clearShown and (width - 28 - clearBtn:GetWidth() - SEARCH_CONTROL_GAP) or (width - 20)
            H.LayoutLevelRow(levelAvail)
            levelRow:ClearAllPoints()
            levelRow:SetPoint("TOPLEFT", tray, "TOPLEFT", 10, row2Y)
            clearBtn:ClearAllPoints()
            clearBtn:SetPoint("TOPRIGHT", tray, "TOPRIGHT", -8, row2Y - (levelRow:GetHeight() - clearBtn:GetHeight()) / 2)

            local nextH = classRowH + 14 + levelRow:GetHeight() + 8
            if tray:GetHeight() ~= nextH then
                tray:SetHeight(nextH)
            end
            return
        end

        classBar:SetScale(1)
        local rightSpace = (clearShown and (clearBtn:GetWidth() + SEARCH_CONTROL_GAP) or 0) + 20
        H.LayoutLevelRow(width - 20 - fullClassW - rightSpace - SEARCH_CONTROL_GAP)
        rightSpace = rightSpace + levelRow:GetWidth() + SEARCH_CONTROL_GAP

        local available = max(btnSize, width - 20 - headingW - rightSpace)
        local cols = min(#Filters.CLASS_ORDER, max(1, floor((available + gap) / stride)))
        local barH = ceil(#Filters.CLASS_ORDER / cols) * stride - gap
        classBar:SetSize(headingW + cols * stride - gap, barH)
        classBar:ClearAllPoints()
        classBar:SetPoint("TOPLEFT", tray, "TOPLEFT", 10, -8)

        for idx, classFile in ipairs(Filters.CLASS_ORDER) do
            local slot = idx - 1
            local btn = classButtons[classFile]
            btn:ClearAllPoints()
            btn:SetPoint("TOPLEFT", headingW + (slot % cols) * stride, -floor(slot / cols) * stride)
        end

        levelRow:ClearAllPoints()
        levelRow:SetPoint("TOPRIGHT", tray, "TOPRIGHT", -8, -8 - (btnSize - levelRow:GetHeight()) / 2)
        clearBtn:ClearAllPoints()
        clearBtn:SetPoint("RIGHT", levelRow, "LEFT", -SEARCH_CONTROL_GAP, 0)

        local nextH = barH + 16
        if tray:GetHeight() ~= nextH then
            tray:SetHeight(nextH)
        end
    end

    tray.Relayout = LayoutTray
    tray:SetScript("OnSizeChanged", LayoutTray)
    LayoutTray(tray, tray:GetWidth())
    return tray
end

function H.BuildFooter(parent)
    local footerBg = parent:CreateTexture(nil, "BORDER")
    footerBg:SetPoint("BOTTOMLEFT", 0, 0)
    footerBg:SetPoint("BOTTOMRIGHT", 0, 0)
    footerBg:SetHeight(FOOTER_H)
    footerBg:SetColorTexture(unpack(C.footerBg))

    local footerRule = parent:CreateTexture(nil, "BORDER", nil, 1)
    footerRule:SetPoint("BOTTOMLEFT", FOOTER_PADDING, FOOTER_H)
    footerRule:SetPoint("BOTTOMRIGHT", -FOOTER_PADDING, FOOTER_H)
    footerRule:SetHeight(1)
    footerRule:SetColorTexture(unpack(C.footerRule))

    footerLabel = Style.Label(parent, "", "XiusLFGTextFont")
    footerLabel:SetPoint("LEFT", parent, "BOTTOMLEFT", 12, FOOTER_H / 2)
    footerLabel:SetJustifyH("LEFT")
    footerLabel:SetWordWrap(false)
    footerLabel:SetMaxLines(1)

    whisperBtn = Style.CreateWhisperButton(parent)
    whisperBtn:SetSize(132, WHISPER_BUTTON_H)
    whisperBtn:SetPoint("BOTTOMRIGHT", -FOOTER_PADDING, FOOTER_PADDING)
    whisperBtn:SetScript("OnClick", function()
        Browse.ToggleWhispers()
    end)

    settingsBtn = Style.CreateDarkButton(parent, "Settings", "GameFontNormal")
    settingsBtn:SetSize(90, 28)
    settingsBtn:SetScript("OnClick", function()
        if ns.Options and ns.Options.Open then
            ns.Options.Open("features")
        end
    end)
end

function H.LayoutFooterButtons()
    if not settingsBtn or not mainFrame then
        return
    end
    local showW = Fn.IsFeatureEnabled("whisperList")
    if whisperBtn then
        whisperBtn:SetShown(showW)
    end
    settingsBtn:ClearAllPoints()
    if showW and whisperBtn then
        settingsBtn:SetPoint("RIGHT", whisperBtn, "LEFT", -SEARCH_CONTROL_GAP, 0)
    else
        settingsBtn:SetPoint("BOTTOMRIGHT", mainFrame, "BOTTOMRIGHT", -FOOTER_PADDING, FOOTER_PADDING + 1)
    end
    if footerLabel then
        footerLabel:SetPoint("RIGHT", settingsBtn, "LEFT", -SEARCH_CONTROL_GAP, 0)
    end
end

function H.LayoutBody(parent, tray)
    local body = CreateFrame("Frame", nil, parent)
    body:SetPoint("TOPLEFT", tray, "BOTTOMLEFT", -2, -7)
    body:SetPoint("TOPRIGHT", tray, "BOTTOMRIGHT", 2, -7)
    body:SetPoint("BOTTOMLEFT", parent, "BOTTOMLEFT", 6, FOOTER_H + 2)
    parent.body = body

    groupsPane = H.CreateScrollPane(body, "group")
    playersPane = H.CreateScrollPane(body, "player")

    body:SetScript("OnSizeChanged", function(self)
        local w, h = self:GetSize()
        w, h = Fn.Num(w), Fn.Num(h)
        if not w or not h or w <= 0 or h <= 0 then
            return
        end
        if w < 640 then
            local gH = max(60, floor((h - PANE_GAP) * 0.48))
            local pH = max(60, h - gH - PANE_GAP)
            groupsPane:ClearAllPoints()
            groupsPane:SetPoint("TOPLEFT", body, "TOPLEFT")
            groupsPane:SetSize(w, gH)
            playersPane:ClearAllPoints()
            playersPane:SetPoint("TOPLEFT", groupsPane, "BOTTOMLEFT", 0, -PANE_GAP)
            playersPane:SetSize(w, pH)
        else
            local paneW = (w - PANE_GAP) / 2
            groupsPane:ClearAllPoints()
            groupsPane:SetPoint("TOPLEFT", body, "TOPLEFT")
            groupsPane:SetSize(paneW, h)
            playersPane:ClearAllPoints()
            playersPane:SetPoint("TOPLEFT", groupsPane, "TOPRIGHT", PANE_GAP, 0)
            playersPane:SetSize(paneW, h)
        end
    end)
end

---------------------------------------------------------------------------
-- Header gradient & panel lifecycle
---------------------------------------------------------------------------

function H.UpdateHeaderGradient()
    if not headerBackground or not headerFill or not filterFill or not filterTray then
        return
    end
    local topR, topG, topB = C.headerTop[1], C.headerTop[2], C.headerTop[3]
    local botR, botG, botB = C.headerBottom[1], C.headerBottom[2], C.headerBottom[3]
    local hHeight = Fn.Num(headerBackground:GetHeight()) or 56
    local tHeight = Fn.Num(filterTray:GetHeight()) or 50
    local denom = hHeight + tHeight + 4
    local progress = denom > 0 and (hHeight / denom) or 0.52
    local seamR = topR + (botR - topR) * progress
    local seamG = topG + (botG - topG) * progress
    local seamB = topB + (botB - topB) * progress
    Style.SetGradient(headerFill, "VERTICAL", seamR, seamG, seamB, 1, topR, topG, topB, 1)
    Style.SetGradient(filterFill, "VERTICAL", botR, botG, botB, 1, seamR, seamG, seamB, 1)
end

function H.OnBrowsePanelShow()
    if headerBackground then
        headerBackground:Show()
    end
    H.SyncFinderSize()
    H.LayoutPlaystyleFilter()
    H.LayoutFooterButtons()
    H.UpdateHeaderGradient()
    Browse.Refresh(true)
    Browse.SyncSidePanels()
end

function H.OnBrowsePanelHide()
    if headerBackground then
        headerBackground:Hide()
    end
    Browse.SyncSidePanels()
    H.DeferSyncFinderSize()
end

---------------------------------------------------------------------------
-- Panel + host attachment
---------------------------------------------------------------------------

function H.BuildBrowsePanel(host)
    if mainFrame then
        return mainFrame
    end
    Style.EnsureFonts()

    local panel = CreateFrame("Frame", "XiusLFGBrowsePanel", host)
    panel:SetFrameLevel((Fn.Num(host:GetFrameLevel()) or 1) + 10)
    panel:EnableMouse(true)
    panel:Hide()
    panel:SetPoint("TOPLEFT", host, "TOPLEFT", 6, -82)
    panel:SetPoint("BOTTOMRIGHT", host, "BOTTOMRIGHT", -6, 8)

    headerBackground = CreateFrame("Frame", nil, host)
    headerBackground:SetFrameLevel(Fn.Num(host:GetFrameLevel()) or 1)
    headerBackground:EnableMouse(false)
    headerBackground:SetPoint("TOPLEFT", host, "TOPLEFT", 6, -26)
    headerBackground:SetPoint("BOTTOMRIGHT", panel, "TOPRIGHT", 0, 0)
    headerFill = headerBackground:CreateTexture(nil, "BACKGROUND", nil, -6)
    headerFill:SetAllPoints()
    headerBackground:Hide()

    local tray = H.BuildFilterTray(panel)

    filterFill = panel:CreateTexture(nil, "BORDER", nil, 1)
    filterFill:SetPoint("TOPLEFT", panel, "TOPLEFT", 0, 0)
    filterFill:SetPoint("BOTTOMRIGHT", tray, "BOTTOMRIGHT", 8, 0)

    local backing = panel:CreateTexture(nil, "BACKGROUND")
    backing:SetPoint("TOPLEFT", tray, "BOTTOMLEFT", -8, 0)
    backing:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", 0, 0)
    backing:SetColorTexture(unpack(C.window))

    local art = panel:CreateTexture(nil, "BORDER")
    art:SetAllPoints(backing)
    if Style.HasAtlas("groupfinder-background") then
        art:SetAtlas("groupfinder-background", false)
        art:SetAlpha(0.58)
    else
        art:SetTexture("Interface\\FrameGeneral\\UI-Background-Rock")
        art:SetHorizTile(true)
        art:SetVertTile(true)
        art:SetAlpha(0.42)
    end

    tray:HookScript("OnSizeChanged", H.UpdateHeaderGradient)
    H.UpdateHeaderGradient()

    H.BuildPlaystyleDropdown(panel)
    H.LayoutBody(panel, tray)
    H.BuildFooter(panel)
    H.LayoutFooterButtons()

    panel:SetScript("OnShow", H.OnBrowsePanelShow)
    panel:SetScript("OnHide", H.OnBrowsePanelHide)
    panel:SetScript("OnSizeChanged", function()
        H.LayoutPlaystyleFilter()
        H.UpdateHeaderGradient()
    end)

    mainFrame = panel
    return panel
end

function H.EnsureGroupFinderLoaded()
    if _G.LFGParentFrame and _G.LFGBrowseFrame then
        return true
    end
    if type(_G.GroupFinderVanillaStyle_LoadUI) == "function" then
        pcall(_G.GroupFinderVanillaStyle_LoadUI)
    elseif _G.C_AddOns and type(_G.C_AddOns.LoadAddOn) == "function" then
        pcall(_G.C_AddOns.LoadAddOn, "Blizzard_GroupFinder_VanillaStyle")
    end
    return _G.LFGParentFrame ~= nil and _G.LFGBrowseFrame ~= nil
end

function H.OpenBrowseTab()
    local tabIndex = _G.LFGPARENT_BROWSING_TAB_INDEX or 2
    if type(_G.LFGVanilla_ShowFrame) == "function" then
        pcall(_G.LFGVanilla_ShowFrame, tabIndex)
    end
end

function H.ShowBrowseUI()
    if not mainFrame then
        return
    end
    if not H.IsBrowsePageActive() then
        if mainFrame:IsShown() then
            mainFrame:Hide()
        end
        H.SyncFinderSize()
        return
    end
    H.SyncFinderSize()
    if not mainFrame:IsShown() then
        mainFrame:Show()
    else
        Browse.Refresh(true)
        Browse.SyncSidePanels()
    end
end

function H.HideBrowseUI()
    if mainFrame and mainFrame:IsShown() then
        mainFrame:Hide()
    else
        if headerBackground then
            headerBackground:Hide()
        end
        Browse.SyncSidePanels()
        H.SyncFinderSize()
        H.DeferSyncFinderSize()
    end
end

function H.TryAttach()
    if attached then
        return true
    end
    if not H.EnsureGroupFinderLoaded() then
        return false
    end
    local host = _G.LFGBrowseFrame
    local finder = _G.LFGParentFrame
    if not host or not finder then
        return false
    end
    attached = true
    browseHost = host
    parentFrame = finder
    listingFrame = _G.LFGListingFrame
    H.CaptureStockSize(finder)
    local panel = H.BuildBrowsePanel(host)
    H.AttachFinderDragging(finder)
    H.AttachResizeHandle(panel, finder)

    host:HookScript("OnShow", H.ShowBrowseUI)
    host:HookScript("OnHide", H.HideBrowseUI)

    if host.SearchingSpinner then
        host.SearchingSpinner:HookScript("OnShow", function()
            Listings.InvalidateAll()
            Browse.QueueRefresh()
        end)
        host.SearchingSpinner:HookScript("OnHide", function()
            Browse.QueueRefresh()
        end)
    end

    local function QueueFresh()
        Listings.InvalidateAll()
        Browse.QueueRefresh()
    end

    if _G.hooksecurefunc then
        if type(host.UpdateResultList) == "function" then
            _G.hooksecurefunc(host, "UpdateResultList", QueueFresh)
        end
        if type(host.UpdateResults) == "function" then
            _G.hooksecurefunc(host, "UpdateResults", QueueFresh)
        end
    end

    local function HookDropdownRefresh(dd)
        if dd and _G.hooksecurefunc then
            if type(dd.ValueSetSelected) == "function" then
                _G.hooksecurefunc(dd, "ValueSetSelected", QueueFresh)
            end
            if type(dd.ValueReset) == "function" then
                _G.hooksecurefunc(dd, "ValueReset", QueueFresh)
            end
        end
    end
    HookDropdownRefresh(host.ActivityDropdown)
    HookDropdownRefresh(host.CategoryDropdown)

    if host.RefreshButton and host.RefreshButton.HookScript then
        host.RefreshButton:HookScript("PostClick", QueueFresh)
    end

    if _G.Menu and type(_G.Menu.ModifyMenu) == "function" and host.OptionsButton then
        _G.Menu.ModifyMenu("MENU_LFG_LISTING_SETTINGS", function(owner, root)
            if owner ~= browseHost.OptionsButton or frameFlags.lFGAdded[root] then
                return
            end
            frameFlags.lFGAdded[root] = true
            root:CreateDivider()
            root:CreateButton("Xius LFG Settings", function()
                if ns.Options and ns.Options.Open then
                    ns.Options.Open("features")
                end
            end)
        end)
    end

    local function OnNonBrowseTab()
        H.HideBrowseUI()
        H.SyncFinderSize()
        H.DeferSyncFinderSize()
    end

    if listingFrame then
        listingFrame:HookScript("OnShow", OnNonBrowseTab)
    end

    local whoFrame = _G.LFGWhoListFrame
    if whoFrame then
        whoFrame:HookScript("OnShow", OnNonBrowseTab)
    end

    local function SyncActiveTab()
        if H.IsBrowsePageActive() then
            H.ShowBrowseUI()
        else
            OnNonBrowseTab()
        end
    end

    if _G.hooksecurefunc then
        if type(_G.LFGVanilla_ShowFrame) == "function" then
            _G.hooksecurefunc("LFGVanilla_ShowFrame", SyncActiveTab)
        end
        if type(finder.UpdateTabs) == "function" then
            _G.hooksecurefunc(finder, "UpdateTabs", SyncActiveTab)
        elseif type(_G.LFGParentFrame_UpdateTabs) == "function" then
            _G.hooksecurefunc("LFGParentFrame_UpdateTabs", SyncActiveTab)
        end
    end

    finder:HookScript("OnShow", function()
        H.CaptureStockSize(finder)
        H.PersistDefaultSize(Browse.CharSettings())
        if H.IsBrowsePageActive() then
            H.ShowBrowseUI()
        else
            H.HideBrowseUI()
            H.SyncFinderSize()
        end
        H.DeferSyncFinderSize()
    end)

    finder:HookScript("OnHide", function()
        H.HideBrowseUI()
        H.SyncFinderSize()
    end)

    return true
end

function H.StartAttachWatcher()
    if attachWatcher then
        return
    end
    attachWatcher = CreateFrame("Frame")
    local elapsed = 0
    local stepAcc = 0
    attachWatcher:SetScript("OnUpdate", function(self, dt)
        if type(dt) ~= "number" then
            return
        end
        elapsed = elapsed + dt
        stepAcc = stepAcc + dt
        if stepAcc < 0.5 then
            return
        end
        stepAcc = 0
        if H.TryAttach() or elapsed > 30 then
            self:SetScript("OnUpdate", nil)
        end
    end)
end

---------------------------------------------------------------------------
-- Refresh
---------------------------------------------------------------------------

H.filteredGroups, H.filteredPlayers = {}, {}
function H.FilterListings(all, transient)
    local char = Browse.CharSettings()
    H.EnsurePlaystyles(char)
    local prepared = Filters.Prepare(char)
    local groups = transient and {} or wipe(H.filteredGroups)
    local players = transient and {} or wipe(H.filteredPlayers)
    local hiddenGroups, hiddenPlayers = 0, 0
    for _, entry in ipairs(all) do
        if Filters.Matches(entry, char, prepared) then
            if Filters.IsListingHidden(entry) then
                if entry.isGroup then
                    hiddenGroups = hiddenGroups + 1
                else
                    hiddenPlayers = hiddenPlayers + 1
                end
            elseif entry.isGroup then
                insert(groups, entry)
            else
                insert(players, entry)
            end
        end
    end
    return groups, players, hiddenGroups, hiddenPlayers
end

function Browse.Refresh(force)
    if ns.Whispers and ns.Whispers.RefreshListIfShown then
        ns.Whispers.RefreshListIfShown()
    end
    if Browse.ChatRestricted() then
        Listings.InvalidateAll()
    end
    if not mainFrame then
        return
    end
    if force ~= true and not mainFrame:IsShown() then
        return
    end

    local hostResults = browseHost and Fn.Readable(browseHost.results, "table") or nil
    local all = Listings.CollectSearchResults(hostResults)
    if ns.Whispers and ns.Whispers.SyncListings then
        ns.Whispers.SyncListings(all)
    end

    local groups, players, hiddenGroups, hiddenPlayers = H.FilterListings(all)
    local char = Browse.CharSettings()
    local hideGroupLevels = H.GetBrowseCategory() == 114
    Browse.SortListings(groups, char.listingSort.group, "activity", { hideLevel = hideGroupLevels })
    Browse.SortListings(players, char.listingSort.player, "activity", { playersOnly = true })

    if groupsPane then
        groupsPane:SetListings(groups, hiddenGroups, hideGroupLevels)
        H.RefreshGroupRoleFilterIcons(groupsPane)
    end
    if playersPane then
        playersPane:SetListings(players, hiddenPlayers, false)
    end

    local visible = #groups + #players
    local hiddenTotal = Filters.GetHiddenListingCount()
    if footerLabel then
        if hiddenTotal > 0 then
            footerLabel:SetText(format("%d listings (%d hidden)", visible, hiddenTotal))
        else
            footerLabel:SetText(format("%d listings", visible))
        end
    end

    if whisperBtn then
        local unread = ns.Whispers and ns.Whispers.GetUnreadCount and ns.Whispers.GetUnreadCount() or 0
        if unread > 0 then
            whisperBtn.label:SetText(format("Whispers (%d)", unread))
        else
            whisperBtn.label:SetText("Whispers")
        end
        whisperBtn:SetUnreadGlow(Fn.IsFeatureEnabled("whisperList") and unread > 0)
    end

    H.LayoutFooterButtons()
    Browse.UpdateClassButtons()
    H.UpdateClearButton()
    if playersPane then
        H.RefreshPlayerRoleFilterIcons(playersPane)
    end
    H.UpdatePlaystyleText()

    if minLevelEdit and not minLevelEdit:HasFocus() then
        minLevelEdit:SetText(char.minLevel and tostring(char.minLevel) or "")
    end
    if maxLevelEdit and not maxLevelEdit:HasFocus() then
        maxLevelEdit:SetText(char.maxLevel and tostring(char.maxLevel) or "")
    end
    if ns.Details and ns.Details.RefreshSelection and selectedEntry then
        ns.Details.RefreshSelection(selectedEntry)
    end
    Browse.RefreshSelectionHighlight()
end

---------------------------------------------------------------------------
-- Public API
---------------------------------------------------------------------------

function Browse.SyncSearchEvents(open)
    if not eventFrame then
        return
    end
    if open then
        eventFrame:RegisterEvent("LFG_LIST_SEARCH_RESULTS_RECEIVED")
        eventFrame:RegisterEvent("LFG_LIST_SEARCH_RESULT_UPDATED")
        eventFrame:RegisterEvent("LFG_LIST_UPDATE_SEARCH_RESULTS")
        eventFrame:RegisterEvent("LFG_LIST_SEARCH_FAILED")
        eventFrame:RegisterEvent("DISPLAY_SIZE_CHANGED")
        eventFrame:RegisterEvent("UI_SCALE_CHANGED")
        if not eventFrame._rosterCallback then
            eventFrame:RegisterEvent("GROUP_ROSTER_UPDATE")
        end
        return
    end
    eventFrame:UnregisterEvent("LFG_LIST_SEARCH_RESULTS_RECEIVED")
    eventFrame:UnregisterEvent("LFG_LIST_SEARCH_RESULT_UPDATED")
    eventFrame:UnregisterEvent("LFG_LIST_UPDATE_SEARCH_RESULTS")
    eventFrame:UnregisterEvent("LFG_LIST_SEARCH_FAILED")
    eventFrame:UnregisterEvent("DISPLAY_SIZE_CHANGED")
    eventFrame:UnregisterEvent("UI_SCALE_CHANGED")
    eventFrame:UnregisterEvent("GROUP_ROSTER_UPDATE")
end

function Browse.OnLoaded()
    if eventFrame then
        return
    end
    eventFrame = CreateFrame("Frame")
    local core = _G.XiusCore or _G.XiusUI
    if type(core) == "table" and type(core.RegisterCallback) == "function" then
        eventFrame._rosterCallback = true
        core:RegisterCallback("XIUS_ROSTER_UPDATED", eventFrame, function()
            if mainFrame and mainFrame:IsVisible() then
                Listings.InvalidateAll()
                Browse.QueueRefresh()
            end
        end)
    end
    eventFrame:RegisterEvent("ADDON_LOADED")
    eventFrame:SetScript("OnEvent", function(_, event, arg1)
        if event == "ADDON_LOADED" then
            if arg1 == "Blizzard_GroupFinder_VanillaStyle" or arg1 == addonName then
                H.TryAttach()
                if attached then
                    eventFrame:UnregisterEvent("ADDON_LOADED")
                else
                    H.StartAttachWatcher()
                end
            end
            return
        end
        if event == "PLAYER_REGEN_ENABLED" then
            if eventFrame then
                eventFrame:UnregisterEvent("PLAYER_REGEN_ENABLED")
            end
            for key, fn in pairs(combatDeferred) do
                combatDeferred[key] = nil
                pcall(fn)
            end
            return
        end
        if event == "DISPLAY_SIZE_CHANGED" or event == "UI_SCALE_CHANGED" then
            if mainFrame and mainFrame:IsVisible() then
                H.DeferSyncFinderSize()
            end
            return
        end
        if event == "LFG_LIST_SEARCH_RESULT_UPDATED" then
            Listings.Invalidate(Fn.Num(arg1))
        else
            Listings.InvalidateAll()
        end
        Browse.QueueRefresh()
    end)
    H.StartAttachWatcher()
end

function Browse.OnLogin()
    H.PersistDefaultSize(Browse.CharSettings())
    H.TryAttach()
    if not attached then
        H.StartAttachWatcher()
    end
end

function Browse.Toggle()
    if Fn.InCombatLocked() then
        return
    end
    H.EnsureGroupFinderLoaded()
    H.TryAttach()
    local finder = parentFrame or _G.LFGParentFrame
    if not finder or not mainFrame then
        Fn.Print("Group Finder is not available yet.")
        return
    end
    local browseOpen = finder:IsShown() and H.IsBrowsePageActive() and mainFrame:IsShown()
    if browseOpen then
        if type(_G.HideUIPanel) == "function" then
            pcall(_G.HideUIPanel, finder)
        end
        return
    end
    if type(_G.ShowUIPanel) == "function" then
        pcall(_G.ShowUIPanel, finder)
    end
    H.OpenBrowseTab()
    H.SyncFinderSize()
    H.ShowBrowseUI()
end

function Browse.ToggleWhispers()
    if not Fn.IsFeatureEnabled("whisperList") then
        return
    end
    if ns.Whispers and ns.Whispers.Toggle then
        ns.Whispers.Toggle()
        Browse.SyncSidePanels()
    end
end

function Browse.ResetSize()
    if Fn.InCombatLocked() then
        pendingResizeReset = true
        return
    end
    local char = Browse.CharSettings()
    char.browseWidth = DEFAULT_W
    char.browseHeight = DEFAULT_H
    H.SyncFinderSize()
end

function Browse.OnOptionsChanged()
    H.LayoutFooterButtons()
    Browse.Refresh(true)
    Browse.SyncSidePanels()
end

function Browse.ClearSelection()
    selectedEntry = nil
    Browse.RefreshSelectionHighlight()
    Browse.SyncSidePanels()
end

function Browse.GetSelectedEntry()
    return selectedEntry
end

function Browse.GetDetailsAnchor()
    return mainFrame
end

function Browse.GetMainFrame()
    return mainFrame
end

local function AppendSelectedIDs(dst, seen, raw)
    local num = Fn.Num(raw)
    if num then
        if num > 0 and num % 1 == 0 and not seen[num] then
            seen[num] = true
            dst[#dst + 1] = num
        end
        return
    end
    local tbl = Fn.Readable(raw, "table")
    if not tbl then
        return
    end
    if Fn.Num(tbl[1]) then
        for i = 1, #tbl do
            local id = Fn.Num(tbl[i])
            if id and id > 0 and id % 1 == 0 and not seen[id] then
                seen[id] = true
                dst[#dst + 1] = id
            end
        end
        return
    end
    for key, val in pairs(tbl) do
        if Fn.Readable(val, "boolean") == true then
            local id = Fn.Num(key)
            if id and id > 0 and id % 1 == 0 and not seen[id] then
                seen[id] = true
                dst[#dst + 1] = id
            end
        end
    end
end

function Browse.GetSelectedActivityIDs(entry)
    local ids, seen = {}, {}
    local dd = browseHost and browseHost.ActivityDropdown
    if dd then
        local methods = { "GetSelectedActivities", "GetSelectedValues", "GetValue" }
        for i = 1, #methods do
            local fn = dd[methods[i]]
            if type(fn) == "function" then
                local ok, val = pcall(fn, dd)
                if ok then
                    AppendSelectedIDs(ids, seen, val)
                    if #ids > 0 then
                        return ids
                    end
                end
            end
        end
        local fields = { "selectedValues", "selectedActivities", "activityIDs" }
        for i = 1, #fields do
            AppendSelectedIDs(ids, seen, dd[fields[i]])
            if #ids > 0 then
                return ids
            end
        end
        if type(dd.ValueIsSelected) == "function" and type(entry) == "table" then
            local entryIDs = Fn.Readable(entry.activityIDs, "table")
            if entryIDs then
                for i = 1, #entryIDs do
                    local id = Fn.Num(entryIDs[i])
                    if id and id > 0 and id % 1 == 0 and not seen[id] then
                        local ok, selected = pcall(dd.ValueIsSelected, dd, id)
                        if ok and Fn.Readable(selected, "boolean") == true then
                            seen[id] = true
                            ids[#ids + 1] = id
                        end
                    end
                end
                if #ids > 0 then
                    return ids
                end
            end
        end
    end
    local lfg = _G.C_LFGList
    if type(lfg) == "table" and type(lfg.GetAdvancedFilter) == "function" then
        local adv = Fn.Readable(Fn.SafeCall(lfg.GetAdvancedFilter), "table")
        if adv then
            AppendSelectedIDs(ids, seen, adv.activities)
        end
    end
    return ids
end

local function CountResults(fn)
    if not (C_LFGList and type(fn) == "function") then
        return 0
    end
    local a, b = Fn.SafeCall(fn)
    local tbl = Fn.Readable(b, "table") or Fn.Readable(a, "table")
    return tbl and #tbl or 0
end

function Browse.DebugStatus()
    local hostResults = browseHost and Fn.Readable(browseHost.results, "table") or nil
    local all = Listings.CollectSearchResults(hostResults)
    local groups, players, hiddenGroups, hiddenPlayers = H.FilterListings(all, true)
    local char = Browse.CharSettings()
    local prepared = Filters.Prepare(char)
    local shown = mainFrame and mainFrame:IsShown() and true or false
    local restricted = Browse.ChatRestricted()
    Fn.Print(format(
        "attached=%s shown=%s cat=%s restricted=%s | host=%d filtered=%d raw=%d collected=%d -> groups=%d players=%d (hidden=%d/%d)",
        tostring(attached and true or false),
        tostring(shown),
        tostring(H.GetBrowseCategory()),
        tostring(restricted),
        hostResults and #hostResults or 0,
        CountResults(C_LFGList and C_LFGList.GetFilteredSearchResults),
        CountResults(C_LFGList and C_LFGList.GetSearchResults),
        #all,
        #groups,
        #players,
        hiddenGroups,
        hiddenPlayers
    ))
    Fn.Print(format(
        "filters: lvl=%s-%s groupRoles=%s playerRoles=%s classes=%s allPlaystyles=%s",
        tostring(prepared.minimum or "*"),
        tostring(prepared.maximum or "*"),
        tostring(prepared.groupRoles and true or false),
        tostring(prepared.playerRoles and true or false),
        tostring(prepared.includedClasses and true or false),
        tostring(prepared.allPlaystyles and true or false)
    ))
end
