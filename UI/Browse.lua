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

function Browse.SyncSidePanels()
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
    -- Stay behind XiusLFGBrowsePanel (+10) so top bar buttons (Clear, <, All, Groups, Players, Refresh)
    -- are never intercepted by the drag handle.
    handle:SetFrameLevel(max(1, (Fn.Num(finder:GetFrameLevel()) or 1) + 2))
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

local rowMeta = setmetatable({}, { __mode = "k" })

function H.FormatCompositionTag(entry)
    if not entry then
        return ""
    end
    if entry.isGroup then
        local counts = entry.roleCounts or {}
        local openings = entry.openings or {}
        local tHave = Fn.Num(counts.TANK) or 0
        local hHave = Fn.Num(counts.HEALER) or 0
        local dHave = Fn.Num(counts.DAMAGER) or 0
        local tNeed = Fn.Num(openings.TANK) or 0
        local hNeed = Fn.Num(openings.HEALER) or 0
        local dNeed = Fn.Num(openings.DAMAGER) or 0
        if (tHave + hHave + dHave) > 0 or (tNeed + hNeed + dNeed) > 0 then
            local tMax = max(tHave, tHave + tNeed)
            local hMax = max(hHave, hHave + hNeed)
            local dMax = max(dHave, dHave + dNeed)
            if tMax == 0 and hMax == 0 and dMax == 0 then
                local needs = {}
                if openings.TANK then needs[#needs + 1] = "|cff66B2FFTank|r" end
                if openings.HEALER then needs[#needs + 1] = "|cff5CE675Heal|r" end
                if openings.DAMAGER then needs[#needs + 1] = "|cffFF7359DPS|r" end
                if #needs > 0 then
                    return "|cffD8CCA8Needs:|r " .. table.concat(needs, ", ")
                end
            else
                return format("|cff66B2FFT:|r %d/%d · |cff5CE675H:|r %d/%d · |cffFF7359D:|r %d/%d",
                    tHave, tMax, hHave, hMax, dHave, dMax)
            end
        end
        local needs = {}
        if openings.TANK then needs[#needs + 1] = "|cff66B2FFTank|r" end
        if openings.HEALER then needs[#needs + 1] = "|cff5CE675Heal|r" end
        if openings.DAMAGER then needs[#needs + 1] = "|cffFF7359DPS|r" end
        if #needs > 0 then
            return "|cffD8CCA8Needs:|r " .. table.concat(needs, ", ")
        end
        local num = Fn.Num(entry.numMembers) or Fn.Num(entry.memberCount)
        return num and format("|cffF0E6D2%d members|r", num) or "|cffF0E6D2Group|r"
    else
        local roles = entry.roles or (entry.leader and entry.leader.roles) or {}
        local parts = {}
        if roles.TANK then parts[#parts + 1] = "|cff66B2FFTank|r" end
        if roles.HEALER then parts[#parts + 1] = "|cff5CE675Heal|r" end
        if roles.DAMAGER then parts[#parts + 1] = "|cffFF7359DPS|r" end
        return #parts > 0 and table.concat(parts, " |cff8C6F3F·|r ") or "|cffF0E6D2Solo|r"
    end
end

function H.UpdateRowCompositionIcons(meta, entry)
    if not meta then
        return
    end
    if entry.isGroup then
        local counts = entry.roleCounts or {}
        local openings = entry.openings or {}
        for i, key in ipairs(ROLE_KEYS) do
            local slot = meta.groupRoleSlots and meta.groupRoleSlots[i]
            if slot then
                local have = Fn.Num(counts[key]) or 0
                local need = Fn.Num(openings[key]) or 0
                local maxC = max(have, have + need)
                slot.icon:Show()
                slot.count:SetText(format("%d/%d", have, maxC))
                slot.count:SetTextColor(need > 0 and 1 or 0.90, need > 0 and 0.92 or 0.86, need > 0 and 0.55 or 0.78)
                slot.count:Show()
                slot.icon:SetAlpha((have > 0 or need > 0) and 1 or 0.45)
            end
        end
        if meta.playerRoleIcons then
            for i = 1, 3 do meta.playerRoleIcons[i]:Hide() end
        end
    else
        if meta.groupRoleSlots then
            for i = 1, 3 do
                meta.groupRoleSlots[i].icon:Hide()
                meta.groupRoleSlots[i].count:Hide()
            end
        end
        local roles = entry.roles or (entry.leader and entry.leader.roles) or {}
        local activeKeys = {}
        for _, key in ipairs(ROLE_KEYS) do
            if roles[key] then
                activeKeys[#activeKeys + 1] = key
            end
        end
        if #activeKeys == 0 then
            activeKeys[1] = "DAMAGER"
        end
        local iconSize, gap = 16, 6
        local totalW = #activeKeys * iconSize + (#activeKeys - 1) * gap
        local startX = -floor(totalW / 2) + floor(iconSize / 2)
        for i = 1, 3 do
            local tex = meta.playerRoleIcons and meta.playerRoleIcons[i]
            if tex then
                local key = activeKeys[i]
                if key then
                    Style.SetRoleGlyph(tex, key, false)
                    tex:ClearAllPoints()
                    tex:SetPoint("CENTER", meta.compPill, "CENTER", startX + (i - 1) * (iconSize + gap), 0)
                    tex:Show()
                else
                    tex:Hide()
                end
            end
        end
    end
end

function H.SyncRowActionVisibility(row)
    local meta = rowMeta[row]
    if not meta then
        return
    end
    local ent = meta.entry
    local show = ent ~= nil and not ent.isDelisted and not ent.hasSelf
    if meta.whisperBtn then
        meta.whisperBtn:SetShown(show and true or false)
    end
    if meta.requestBtn then
        meta.requestBtn:SetShown(show and true or false)
    end
end

function H.UpdateRow(row, entry, rowIndex, hideGroupLevels, contentWidth)
    row.entry = entry
    local meta = rowMeta[row]
    if meta then
        meta.entry = entry
    end
    if not entry then
        row:Hide()
        return
    end
    row:Show()

    local striped = (rowIndex % 2) == 0
    local zebra = striped and C.rowEven or C.rowOdd
    row.fill:SetColorTexture(zebra[1], zebra[2], zebra[3], zebra[4] or 0.96)

    local leader = entry.leader
    local name = Fn.Text(entry.name) or (leader and Fn.Text(leader.name)) or "?"
    local classFile = entry.class or (leader and leader.class)
    local cr, cg, cb = Style.ClassColorRGB(classFile)
    if not classFile then
        cr, cg, cb = 1, 209 / 255, 0
    end
    local selfTag = entry.hasSelf and (entry.isGroup and " |cffFFD100[Your Group]|r" or " |cffFFD100[You]|r") or ""
    local displayName = name .. selfTag
    row.name:SetText(displayName)
    row.name:SetTextColor(cr, cg, cb)
    if meta and meta.classBar then
        meta.classBar:SetColorTexture(cr, cg, cb, 0.98)
    end

    row.activity:SetText(H.ActivityLabel(entry))
    row.activity:SetTextColor(unpack(C.textActivity))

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
    else
        row.level:SetText(entry.level and tostring(entry.level) or "—")
    end
    row.level:SetTextColor(unpack(C.textLevel))

    if meta then
        H.UpdateRowCompositionIcons(meta, entry)
    end

    local enabled = not (entry.isDelisted or entry.hasSelf or Browse.ChatRestricted())
    local reqW, whispW = 68, 68
    if meta and meta.requestBtn then
        meta.requestBtn:SetEnabled(enabled)
        local reqText = entry.isDelisted and "Delisted" or (entry.isGroup and "Request" or "Invite")
        reqW = Style.SetButtonText(meta.requestBtn, reqText, 68, 22)
        if meta.requestLbl then
            meta.requestLbl:SetTextColor(enabled and 1 or 0.72, enabled and 0.84 or 0.66, enabled and 0.20 or 0.55)
        end
    end
    if meta and meta.whisperBtn then
        meta.whisperBtn:SetEnabled(enabled)
        whispW = Style.FitButtonWidth(meta.whisperBtn, 68, 22)
        if meta.whisperLbl then
            meta.whisperLbl:SetTextColor(enabled and 0.95 or 0.72, enabled and 0.92 or 0.68, enabled and 0.84 or 0.60)
        end
    end

    -- Responsive column placement within contentWidth
    local w = max(320, contentWidth or 680)
    local actionW = max(152, reqW + whispW + 18)
    local levelW = 40
    local compW = 166
    local levelX = w - actionW - levelW - 8
    local compX = levelX - compW - 8
    local leftW = max(120, compX - 16)

    row.name:ClearAllPoints()
    row.name:SetPoint("TOPLEFT", 10, -5)
    row.name:SetWidth(leftW)

    row.activity:ClearAllPoints()
    row.activity:SetPoint("TOPLEFT", 10, -24)
    row.activity:SetWidth(leftW)

    if hasNote then
        row.noteIcon:ClearAllPoints()
        row.noteIcon:SetPoint("TOPLEFT", 10, -43)
        row.note:ClearAllPoints()
        row.note:SetPoint("TOPLEFT", 28, -42)
        row.note:SetPoint("TOPRIGHT", -12, -42)
    end

    if meta and meta.compPill then
        meta.compPill:ClearAllPoints()
        meta.compPill:SetPoint("LEFT", row, "LEFT", compX, hasNote and 6 or 0)
        meta.compPill:SetSize(compW, 20)
    end

    row.level:ClearAllPoints()
    row.level:SetPoint("LEFT", row, "LEFT", levelX, hasNote and 6 or 0)
    row.level:SetWidth(levelW)

    H.SyncRowActionVisibility(row)

    -- Keep all rows crisp and legible (minimum 0.80 alpha for delisted/own listings)
    row:SetAlpha((entry.isDelisted or entry.hasSelf) and 0.85 or 1)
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
    if ent.isGroup and type(ent.members) == "table" and #ent.members > 0 then
        tt:AddLine(" ")
        tt:AddLine("Group Roster:", 1, 209 / 255, 0)
        for i = 1, min(10, #ent.members) do
            local m = ent.members[i]
            if type(m) == "table" then
                local mName = Fn.Text(m.name) or "?"
                local mLvl = Fn.Num(m.level)
                local mr, mg, mb = Style.ClassColorRGB(m.class)
                tt:AddDoubleLine(mName, mLvl and ("Lv " .. tostring(mLvl)) or "", mr, mg, mb, 0.88, 0.84, 0.74)
            end
        end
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
        return false
    end
    local target = Fn.Text(ent.name) or (ent.leader and Fn.Text(ent.leader.name))
    if not target then
        return false
    end
    return Fn.OpenWhisper(target)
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

local function MakeFlatButton(parent, text, w, h, borderColor, textColor)
    local btn = CreateFrame("Button", nil, parent, _G.BackdropTemplateMixin and "BackdropTemplate" or nil)
    btn:SetSize(w, h)
    if btn.SetBackdrop then
        Fn.GuardBackdrop(btn)
        btn:SetBackdrop({
            bgFile = "Interface\\Buttons\\WHITE8X8",
            edgeFile = "Interface\\Buttons\\WHITE8X8",
            tile = false,
            edgeSize = 1,
            insets = { left = 1, right = 1, top = 1, bottom = 1 },
        })
        btn:SetBackdropColor(0.145, 0.125, 0.100, 0.96)
        btn:SetBackdropBorderColor(unpack(borderColor or C.paneBorder))
    end
    local lbl = Style.Label(btn, text, "GameFontHighlightSmall")
    lbl:SetPoint("CENTER", 0, 0)
    if textColor then
        lbl:SetTextColor(unpack(textColor))
    else
        lbl:SetTextColor(unpack(C.textActivity))
    end
    btn:SetScript("OnEnter", function(self)
        if self.SetBackdropColor then self:SetBackdropColor(0.24, 0.195, 0.14, 0.98) end
    end)
    btn:SetScript("OnLeave", function(self)
        if self.SetBackdropColor then self:SetBackdropColor(0.145, 0.125, 0.100, 0.96) end
    end)
    return btn, lbl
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

    -- 2px left class-color accent bar
    local classBar = row:CreateTexture(nil, "ARTWORK")
    classBar:SetPoint("TOPLEFT", row, "TOPLEFT", 0, -1)
    classBar:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 0, 1)
    classBar:SetWidth(2)
    classBar:SetColorTexture(0.6, 0.6, 0.6, 0.9)

    row.marker = row:CreateTexture(nil, "ARTWORK", nil, 1)
    row.marker:SetPoint("TOPLEFT", row, "TOPLEFT", 2, -1)
    row.marker:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 2, 1)
    row.marker:SetWidth(1)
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
            Browse.RefreshSelectionHighlight()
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

    -- Compact role-icon composition / roles pill
    local compPill = CreateFrame("Frame", nil, row, _G.BackdropTemplateMixin and "BackdropTemplate" or nil)
    compPill:SetSize(166, 22)
    if compPill.SetBackdrop then
        Fn.GuardBackdrop(compPill)
        compPill:SetBackdrop({
            bgFile = "Interface\\Buttons\\WHITE8X8",
            edgeFile = "Interface\\Buttons\\WHITE8X8",
            tile = false,
            edgeSize = 1,
            insets = { left = 1, right = 1, top = 1, bottom = 1 },
        })
        compPill:SetBackdropColor(0.095, 0.085, 0.072, 0.95)
        compPill:SetBackdropBorderColor(unpack(C.paneBorder))
    end
    local groupRoleSlots = {}
    for i, key in ipairs(ROLE_KEYS) do
        local xOff = 8 + (i - 1) * 52
        local icon = compPill:CreateTexture(nil, "ARTWORK")
        icon:SetSize(14, 14)
        icon:SetPoint("LEFT", compPill, "LEFT", xOff, 0)
        Style.SetRoleGlyph(icon, key, false)
        local cnt = Style.Label(compPill, "0/0", "GameFontHighlightSmall")
        cnt:SetPoint("LEFT", icon, "RIGHT", 3, 0)
        cnt:SetJustifyH("LEFT")
        cnt:SetWordWrap(false)
        groupRoleSlots[i] = { icon = icon, count = cnt }
    end
    local playerRoleIcons = {}
    for i = 1, 3 do
        local pIcon = compPill:CreateTexture(nil, "ARTWORK")
        pIcon:SetSize(16, 16)
        pIcon:Hide()
        playerRoleIcons[i] = pIcon
    end

    -- Always-visible XiusCore-style Whisper & Request/Invite action buttons (22px height, generous width)
    local reqBtn, reqLbl = Style.CreateBlizzardButton(row, "Request", 68, 22)
    reqBtn:SetPoint("RIGHT", row, "RIGHT", -8, 0)
    reqBtn:RegisterForClicks("LeftButtonUp")
    reqBtn:SetScript("OnClick", function()
        local meta = rowMeta[row]
        local ent = meta and meta.entry
        if not ent then
            return
        end
        if ent.isGroup then
            if ns.Requests and ns.Requests.Start then
                ns.Requests.Start(ent)
            end
        else
            local target = Fn.Text(ent.name) or (ent.leader and Fn.Text(ent.leader.name))
            if ns.Requests and ns.Requests.InvitePlayer and target then
                ns.Requests.InvitePlayer(target, ent)
            end
        end
    end)

    local whispBtn, whispLbl = Style.CreateSecondaryButton(row, "Whisper", 68, 22)
    whispBtn:SetPoint("RIGHT", reqBtn, "LEFT", -4, 0)
    whispBtn:RegisterForClicks("LeftButtonUp")
    whispBtn:SetScript("OnClick", function()
        local meta = rowMeta[row]
        local ent = meta and meta.entry
        if ent then
            H.OpenListingWhisper(ent)
        end
    end)

    local meta = {
        classBar = classBar,
        compPill = compPill,
        groupRoleSlots = groupRoleSlots,
        playerRoleIcons = playerRoleIcons,
        whisperBtn = whispBtn,
        whisperLbl = whispLbl,
        requestBtn = reqBtn,
        requestLbl = reqLbl,
        hovered = false,
        selected = false,
    }
    rowMeta[row] = meta

    row:SetScript("OnEnter", H.ShowRowTooltip)
    row:SetScript("OnLeave", H.HideRowTooltip)
    row:HookScript("OnHide", H.HideRowTooltip)
    row:HookScript("OnClick", H.HideRowTooltip)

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
            local meta = rowMeta[row]
            if meta then
                meta.selected = sel and true or false
                H.SyncRowActionVisibility(row)
            end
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
    if browseHost and browseHost.CategoryDropdown and browseHost.CategoryDropdown.ValueReset then
        pcall(browseHost.CategoryDropdown.ValueReset, browseHost.CategoryDropdown)
    end
    if browseHost and browseHost.ActivityDropdown and browseHost.ActivityDropdown.ValueReset then
        pcall(browseHost.ActivityDropdown.ValueReset, browseHost.ActivityDropdown)
    end
    H.RefreshSidebarToggles()
    H.UpdatePlaystyleText()
    Browse.UpdateClassButtons()
    H.UpdateClearButton()
    Browse.Refresh(true)
end

function H.SaveLevels()
    local char = Browse.CharSettings()
    local minVal = tonumber(minLevelEdit and minLevelEdit:GetText() or "")
    local maxVal = tonumber(maxLevelEdit and maxLevelEdit:GetText() or "")
    char.minLevel = (minVal and minVal > 0) and minVal or nil
    char.maxLevel = (maxVal and maxVal > 0) and maxVal or nil
    Browse.Refresh()
end

local SIDEBAR_W = 220
local SIDEBAR_COLLAPSED_W = 28
local FEED_BAR_H = 30
local ui = {}

function Browse.GetRowMeta(row)
    return row and rowMeta[row] or nil
end

function Browse.GetLayoutParts()
    return ui
end

function H.LayoutPlaystyleFilter()
    if not mainFrame or Fn.InCombatLocked() then
        return
    end
    local collapsed = ui.sidebarCollapsed == true
    local browse = browseHost
    local cat = browse and browse.CategoryDropdown
    local act = browse and browse.ActivityDropdown
    local ref = browse and browse.RefreshButton
    local optBtn = browse and browse.OptionsButton
    if ref and ref.Hide then pcall(ref.Hide, ref) end
    if optBtn and optBtn.Hide then pcall(optBtn.Hide, optBtn) end
    if cat then
        if collapsed then
            pcall(cat.Hide, cat)
        elseif ui.catSlot then
            pcall(cat.SetParent, cat, ui.sidebarBody)
            pcall(cat.ClearAllPoints, cat)
            pcall(cat.SetPoint, cat, "TOPLEFT", ui.catSlot, "TOPLEFT", 0, 0)
            pcall(cat.SetPoint, cat, "TOPRIGHT", ui.catSlot, "TOPRIGHT", 0, 0)
            pcall(cat.Show, cat)
        end
    end
    if act then
        if collapsed then
            pcall(act.Hide, act)
        elseif ui.actSlot then
            pcall(act.SetParent, act, ui.sidebarBody)
            pcall(act.ClearAllPoints, act)
            pcall(act.SetPoint, act, "TOPLEFT", ui.actSlot, "TOPLEFT", 0, 0)
            pcall(act.SetPoint, act, "TOPRIGHT", ui.actSlot, "TOPRIGHT", 0, 0)
            pcall(act.Show, act)
        end
    end
    if playstyleDropDown then
        if collapsed then
            playstyleDropDown:Hide()
        elseif ui.playstyleSlot then
            playstyleDropDown:SetParent(ui.sidebarBody)
            playstyleDropDown:ClearAllPoints()
            playstyleDropDown:SetPoint("TOPLEFT", ui.playstyleSlot, "TOPLEFT", 0, 0)
            playstyleDropDown:SetPoint("TOPRIGHT", ui.playstyleSlot, "TOPRIGHT", 0, 0)
            playstyleDropDown:SetHeight(24)
            playstyleDropDown:SetScale(1)
            playstyleDropDown:Show()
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

local CLASS_SHORT = {
    WARRIOR = "WR", PALADIN = "PL", HUNTER = "HT", ROGUE = "RG", PRIEST = "PR",
    SHAMAN = "SH", MAGE = "MG", WARLOCK = "WL", DRUID = "DR",
}

function H.RefreshSidebarToggles()
    local char = Browse.CharSettings()
    if ui.needRoleBtns then
        for _, key in ipairs(ROLE_KEYS) do
            local pair = ui.needRoleBtns[key]
            if pair then
                local on = char.openings and char.openings[key] == true
                if pair.btn.SetBackdropBorderColor then
                    pair.btn:SetBackdropBorderColor(on and 1 or C.paneBorder[1], on and 0.82 or C.paneBorder[2], on and 0 or C.paneBorder[3], 0.98)
                    pair.btn:SetBackdropColor(on and 0.28 or 0.125, on and 0.20 or 0.110, on and 0.08 or 0.090, 0.96)
                end
                if pair.icon then
                    pair.icon:SetDesaturated(not on)
                    pair.icon:SetAlpha(on and 1 or 0.45)
                end
            end
        end
    end
    if ui.playerRoleBtns then
        for _, key in ipairs(ROLE_KEYS) do
            local pair = ui.playerRoleBtns[key]
            if pair then
                local on = char.playerRoles and char.playerRoles[key] == true
                if pair.btn.SetBackdropBorderColor then
                    pair.btn:SetBackdropBorderColor(on and 1 or C.paneBorder[1], on and 0.82 or C.paneBorder[2], on and 0 or C.paneBorder[3], 0.98)
                    pair.btn:SetBackdropColor(on and 0.28 or 0.125, on and 0.20 or 0.110, on and 0.08 or 0.090, 0.96)
                end
                if pair.icon then
                    pair.icon:SetDesaturated(not on)
                    pair.icon:SetAlpha(on and 1 or 0.45)
                end
            end
        end
    end
    if ui.classFlatBtns then
        for classFile, pair in pairs(ui.classFlatBtns) do
            local state = char.classFilters and char.classFilters[classFile]
            local r, g, b = Style.ClassColorRGB(classFile)
            if pair.btn.SetBackdropBorderColor then
                if state == true then
                    pair.btn:SetBackdropBorderColor(1, 209 / 255, 0, 1)
                    pair.btn:SetBackdropColor(0.26, 0.20, 0.08, 0.96)
                elseif state == false then
                    pair.btn:SetBackdropBorderColor(0.89, 0.30, 0.23, 1)
                    pair.btn:SetBackdropColor(0.36, 0.10, 0.08, 0.96)
                else
                    pair.btn:SetBackdropBorderColor(unpack(C.paneBorder))
                    pair.btn:SetBackdropColor(0.125, 0.110, 0.090, 0.96)
                end
            end
            if pair.icon then
                pair.icon:SetAlpha(state == false and 0.35 or 1)
            end
            if pair.lbl then
                pair.lbl:SetTextColor(r, g, b)
            end
        end
    end
end

function H.SetSidebarCollapsed(collapsed)
    local char = Browse.CharSettings()
    ui.sidebarCollapsed = collapsed and true or false
    char.sidebarCollapsed = ui.sidebarCollapsed
    if ui.sidebar then
        ui.sidebar:SetWidth(ui.sidebarCollapsed and SIDEBAR_COLLAPSED_W or SIDEBAR_W)
    end
    if ui.sidebarTitle then
        ui.sidebarTitle:SetShown(not ui.sidebarCollapsed)
    end
    if ui.sidebarBody then
        ui.sidebarBody:SetShown(not ui.sidebarCollapsed)
    end
    if ui.collapseLbl then
        ui.collapseLbl:SetText(ui.sidebarCollapsed and ">" or "<")
    end
    if ui.sidebarCollapsed then
        if clearBtn then clearBtn:Hide() end
    else
        H.UpdateClearButton()
    end
    H.LayoutPlaystyleFilter()
    if groupsPane and groupsPane.lastEntries then
        H.LayoutRows(groupsPane, groupsPane.lastEntries, groupsPane.lastHideGroupLevels)
    end
    if playersPane and playersPane.lastEntries then
        H.LayoutRows(playersPane, playersPane.lastEntries, playersPane.lastHideGroupLevels)
    end
end

function H.BuildFilterTray(parent)
    local sidebar = CreateFrame("Frame", nil, parent)
    sidebar:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, 0)
    sidebar:SetPoint("BOTTOMLEFT", parent, "BOTTOMLEFT", 0, FOOTER_H)
    sidebar:SetWidth(SIDEBAR_W)
    filterTray = sidebar
    ui.sidebar = sidebar

    local sbBg = sidebar:CreateTexture(nil, "BACKGROUND")
    sbBg:SetAllPoints()
    sbBg:SetColorTexture(unpack(C.sidebarBg or C.paneBg))

    local sbRule = sidebar:CreateTexture(nil, "BORDER")
    sbRule:SetPoint("TOPRIGHT", sidebar, "TOPRIGHT", 0, 0)
    sbRule:SetPoint("BOTTOMRIGHT", sidebar, "BOTTOMRIGHT", 0, 0)
    sbRule:SetWidth(1)
    sbRule:SetColorTexture(unpack(C.paneBorder))

    local sbHead = CreateFrame("Frame", nil, sidebar)
    sbHead:SetPoint("TOPLEFT", sidebar, "TOPLEFT", 0, 0)
    sbHead:SetPoint("TOPRIGHT", sidebar, "TOPRIGHT", -1, 0)
    sbHead:SetHeight(FEED_BAR_H)
    sbHead:SetFrameLevel((Fn.Num(parent:GetFrameLevel()) or 10) + 8)
    local sbHeadBg = sbHead:CreateTexture(nil, "BACKGROUND")
    sbHeadBg:SetAllPoints()
    sbHeadBg:SetColorTexture(0.145, 0.125, 0.100, 0.96)

    local headRule = sbHead:CreateTexture(nil, "BORDER")
    headRule:SetPoint("BOTTOMLEFT")
    headRule:SetPoint("BOTTOMRIGHT")
    headRule:SetHeight(1)
    headRule:SetColorTexture(unpack(C.paneBorder))

    local sbTitle = Style.Label(sbHead, "Filters", "XiusLFGHeadingFont")
    sbTitle:SetPoint("LEFT", sbHead, "LEFT", 10, 0)
    sbTitle:SetTextColor(1, 209 / 255, 0)
    ui.sidebarTitle = sbTitle

    local collapseBtn, collapseLbl = MakeFlatButton(sbHead, "<", 20, 20, C.paneBorder, { 1, 209 / 255, 0 })
    collapseBtn:SetPoint("RIGHT", sbHead, "RIGHT", -4, 0)
    collapseBtn:SetFrameLevel(sbHead:GetFrameLevel() + 4)
    collapseBtn:EnableMouse(true)
    collapseBtn:SetScript("OnClick", function()
        H.SetSidebarCollapsed(not ui.sidebarCollapsed)
    end)
    H.AttachTooltip(collapseBtn, "Toggle Filter Rail", "Collapse or expand the 220px filter sidebar.")
    ui.collapseBtn = collapseBtn
    ui.collapseLbl = collapseLbl

    clearBtn = Style.CreateSecondaryButton(sbHead, "Clear", 54, 22)
    Style.FitButtonWidth(clearBtn, 54, 20)
    clearBtn:SetPoint("RIGHT", collapseBtn, "LEFT", -4, 0)
    clearBtn:SetFrameLevel(sbHead:GetFrameLevel() + 4)
    clearBtn:EnableMouse(true)
    clearBtn:SetScript("OnClick", H.ClearFilters)
    clearBtn:Hide()

    local body = CreateFrame("Frame", nil, sidebar)
    body:SetPoint("TOPLEFT", sbHead, "BOTTOMLEFT", 10, -8)
    body:SetPoint("BOTTOMRIGHT", sidebar, "BOTTOMRIGHT", -10, 8)
    ui.sidebarBody = body

    local y = 0
    local function SectionLabel(text)
        local fs = Style.Label(body, text, "XiusLFGListingActivityFont")
        fs:SetPoint("TOPLEFT", body, "TOPLEFT", 0, y)
        fs:SetTextColor(1, 209 / 255, 0)
        y = y - 16
        return fs
    end

    SectionLabel("Category")
    local catSlot = CreateFrame("Frame", nil, body)
    catSlot:SetPoint("TOPLEFT", body, "TOPLEFT", 0, y)
    catSlot:SetPoint("TOPRIGHT", body, "TOPRIGHT", 0, y)
    catSlot:SetHeight(24)
    ui.catSlot = catSlot
    y = y - 32

    SectionLabel("Activity")
    local actSlot = CreateFrame("Frame", nil, body)
    actSlot:SetPoint("TOPLEFT", body, "TOPLEFT", 0, y)
    actSlot:SetPoint("TOPRIGHT", body, "TOPRIGHT", 0, y)
    actSlot:SetHeight(24)
    ui.actSlot = actSlot
    y = y - 32

    SectionLabel("Playstyle")
    local playSlot = CreateFrame("Frame", nil, body)
    playSlot:SetPoint("TOPLEFT", body, "TOPLEFT", 0, y)
    playSlot:SetPoint("TOPRIGHT", body, "TOPRIGHT", 0, y)
    playSlot:SetHeight(24)
    ui.playstyleSlot = playSlot
    y = y - 34

    SectionLabel("Show groups needing:")
    ui.needRoleBtns = {}
    local roleSize, roleGap = 24, 6
    for idx, key in ipairs(ROLE_KEYS) do
        local btn, lbl = MakeFlatButton(body, "", roleSize, roleSize)
        lbl:Hide()
        btn:SetPoint("TOPLEFT", body, "TOPLEFT", (idx - 1) * (roleSize + roleGap), y)
        local icon = btn:CreateTexture(nil, "ARTWORK")
        icon:SetSize(16, 16)
        icon:SetPoint("CENTER", btn, "CENTER", 0, 0)
        Style.SetRoleGlyph(icon, key, false)
        btn:SetScript("OnClick", function()
            H.ToggleGroupRoleFilter(key, true)
            H.RefreshSidebarToggles()
        end)
        H.AttachTooltip(btn, ROLE_LABELS[key], "Filter groups needing " .. ROLE_LABELS[key] .. ".")
        ui.needRoleBtns[key] = { btn = btn, icon = icon }
    end
    y = y - 34

    SectionLabel("Player roles:")
    ui.playerRoleBtns = {}
    for idx, key in ipairs(ROLE_KEYS) do
        local btn, lbl = MakeFlatButton(body, "", roleSize, roleSize)
        lbl:Hide()
        btn:SetPoint("TOPLEFT", body, "TOPLEFT", (idx - 1) * (roleSize + roleGap), y)
        local icon = btn:CreateTexture(nil, "ARTWORK")
        icon:SetSize(16, 16)
        icon:SetPoint("CENTER", btn, "CENTER", 0, 0)
        Style.SetRoleGlyph(icon, key, false)
        btn:SetScript("OnClick", function()
            H.TogglePlayerRoleFilter(key)
            H.RefreshSidebarToggles()
        end)
        H.AttachTooltip(btn, ROLE_LABELS[key], "Filter solo players by " .. ROLE_LABELS[key] .. " role.")
        ui.playerRoleBtns[key] = { btn = btn, icon = icon }
    end
    y = y - 34

    SectionLabel("Class Filter")
    ui.classFlatBtns = {}
    local sqSize, sqGap, cols = 20, 4, 5
    for idx, classFile in ipairs(Filters.CLASS_ORDER) do
        local slot = idx - 1
        local col = slot % cols
        local rowIdx = floor(slot / cols)
        local btn, lbl = MakeFlatButton(body, CLASS_SHORT[classFile] or "?", sqSize, sqSize)
        btn:SetPoint("TOPLEFT", body, "TOPLEFT", col * (sqSize + sqGap), y - rowIdx * (sqSize + sqGap))
        local icon = btn:CreateTexture(nil, "ARTWORK")
        icon:SetPoint("TOPLEFT", 1, -1)
        icon:SetPoint("BOTTOMRIGHT", -1, 1)
        local coords = _G.CLASS_ICON_TCOORDS and _G.CLASS_ICON_TCOORDS[classFile]
        if coords then
            icon:SetTexture("Interface\\Glues\\CharacterCreate\\UI-CharacterCreate-Classes")
            icon:SetTexCoord(coords[1] + 0.02, coords[2] - 0.02, coords[3] + 0.02, coords[4] - 0.02)
            lbl:Hide()
        else
            icon:Hide()
        end
        btn:SetScript("OnClick", function()
            H.CycleClassFilter(classFile)
            H.RefreshSidebarToggles()
        end)
        local cName = H.ClassDisplayName(classFile)
        H.AttachTooltip(btn, cName, function()
            local state = (Browse.CharSettings().classFilters or {})[classFile]
            if state == true then
                return format("Displaying %ss", cName)
            elseif state == false then
                return format("Hiding %ss", cName)
            end
            return format("No filter for %ss (Click to include/exclude)", cName)
        end)
        ui.classFlatBtns[classFile] = { btn = btn, lbl = lbl, icon = icon }
    end
    local classRows = ceil(#Filters.CLASS_ORDER / cols)
    y = y - (classRows * (sqSize + sqGap)) - 10

    SectionLabel("Level Range")
    levelRow = CreateFrame("Frame", nil, body)
    levelRow:SetPoint("TOPLEFT", body, "TOPLEFT", 0, y)
    levelRow:SetPoint("TOPRIGHT", body, "TOPRIGHT", 0, y)
    levelRow:SetHeight(24)

    minLevelEdit = H.MakeLevelEditBox(levelRow, "minLevel", "Minimum level")
    minLevelEdit:SetPoint("LEFT", levelRow, "LEFT", 0, 0)
    minLevelEdit:SetSize(74, 22)

    local dash = Style.Label(levelRow, "—", "XiusLFGTextFont")
    dash:SetPoint("LEFT", minLevelEdit, "RIGHT", 6, 0)
    dash:SetTextColor(0.62, 0.62, 0.66)

    maxLevelEdit = H.MakeLevelEditBox(levelRow, "maxLevel", "Maximum level")
    maxLevelEdit:SetPoint("LEFT", dash, "RIGHT", 6, 0)
    maxLevelEdit:SetSize(74, 22)

    H.RefreshSidebarToggles()
    return sidebar
end

function H.BuildFooter(parent)
    local footerBg = parent:CreateTexture(nil, "BORDER")
    footerBg:SetPoint("BOTTOMLEFT", 0, 0)
    footerBg:SetPoint("BOTTOMRIGHT", 0, 0)
    footerBg:SetHeight(FOOTER_H)
    footerBg:SetColorTexture(unpack(C.footerBg))

    local footerRule = parent:CreateTexture(nil, "BORDER", nil, 1)
    footerRule:SetPoint("BOTTOMLEFT", 0, FOOTER_H)
    footerRule:SetPoint("BOTTOMRIGHT", 0, FOOTER_H)
    footerRule:SetHeight(1)
    footerRule:SetColorTexture(unpack(C.footerRule))

    footerLabel = Style.Label(parent, "", "XiusLFGTextFont")
    footerLabel:SetPoint("LEFT", parent, "BOTTOMLEFT", 12, FOOTER_H / 2)
    footerLabel:SetJustifyH("LEFT")
    footerLabel:SetWordWrap(false)
    footerLabel:SetMaxLines(1)
    footerLabel:SetTextColor(unpack(C.textLevel))

    settingsBtn = Style.CreateSecondaryButton(parent, "Settings", 82, 24)
    Style.FitButtonWidth(settingsBtn, 82, 22)
    settingsBtn:SetPoint("RIGHT", parent, "BOTTOMRIGHT", -10, FOOTER_H / 2)
    settingsBtn:SetScript("OnClick", function()
        if ns.Options and ns.Options.Open then
            ns.Options.Open("features")
        end
    end)

    local chatBtn = Style.CreateSecondaryButton(parent, "Xius Chat", 88, 24)
    Style.FitButtonWidth(chatBtn, 88, 22)
    chatBtn:SetPoint("RIGHT", settingsBtn, "LEFT", -6, 0)
    chatBtn:SetScript("OnClick", function()
        if ns.Chat and ns.Chat.UI and ns.Chat.UI.Toggle then
            ns.Chat.UI.Toggle()
        end
    end)
    ui.chatFooterBtn = chatBtn

    local myListingBtn = Style.CreateBlizzardButton(parent, "My Listing", 92, 24)
    Style.FitButtonWidth(myListingBtn, 92, 22)
    myListingBtn:SetPoint("RIGHT", chatBtn, "LEFT", -6, 0)
    myListingBtn:SetScript("OnClick", function()
        if ns.Shell and ns.Shell.SelectTab then
            ns.Shell.SelectTab("listing")
        end
    end)
    ui.myListingBtn = myListingBtn
    whisperBtn = nil
end

function H.LayoutFooterButtons()
    if not settingsBtn or not mainFrame then
        return
    end
    local chatOn = ns.Chat and ns.Chat.Fn and ns.Chat.Fn.IsEnabled and ns.Chat.Fn.IsEnabled()
    if ui.chatFooterBtn then
        ui.chatFooterBtn:SetShown(chatOn and true or false)
    end
    if ui.myListingBtn then
        ui.myListingBtn:ClearAllPoints()
        if chatOn and ui.chatFooterBtn then
            ui.myListingBtn:SetPoint("RIGHT", ui.chatFooterBtn, "LEFT", -6, 0)
        else
            ui.myListingBtn:SetPoint("RIGHT", settingsBtn, "LEFT", -6, 0)
        end
    end
    if footerLabel and ui.myListingBtn then
        footerLabel:SetPoint("RIGHT", ui.myListingBtn, "LEFT", -10, 0)
    end
end

function H.SetFeedMode(mode)
    if mode ~= "all" and mode ~= "group" and mode ~= "player" then
        mode = "all"
    end
    local char = Browse.CharSettings()
    char.feedMode = mode
    ui.feedMode = mode
    if ui.feedSegBtns then
        for k, pair in pairs(ui.feedSegBtns) do
            local on = (k == mode)
            pair.btn:SetAlpha(on and 1 or 0.65)
            if pair.edges then
                for i = 1, #pair.edges do
                    pair.edges[i]:SetShown(on)
                end
            end
            if pair.lbl then
                pair.lbl:SetTextColor(on and 1 or C.textActivity[1], on and 0.82 or C.textActivity[2], on and 0 or C.textActivity[3])
            end
        end
    end
    if H.LayoutStackedPanes then
        H.LayoutStackedPanes()
    end
    Browse.Refresh()
end

local STACK_GAP = 10
local PANE_HDR_H = 26
local MIN_PANE_H = 90
local MIN_SPLIT_RATIO = 0.15
local MAX_SPLIT_RATIO = 0.85

function H.ClampSplitRatio(ratio, availH)
    local r = Fn.Num(ratio) or 0.50
    if r < MIN_SPLIT_RATIO then r = MIN_SPLIT_RATIO end
    if r > MAX_SPLIT_RATIO then r = MAX_SPLIT_RATIO end
    if availH and availH > (MIN_PANE_H * 2) then
        local minR = MIN_PANE_H / availH
        local maxR = 1 - minR
        if r < minR then r = minR end
        if r > maxR then r = maxR end
    end
    return r
end

function H.SetSplitRatio(ratio, persist)
    local host = ui.stackHost
    local h = (host and Fn.Num(host:GetHeight())) or 480
    if h < 100 then h = 480 end
    local availH = max(1, h - STACK_GAP)
    local clamped = H.ClampSplitRatio(ratio, availH)
    ui.splitRatio = clamped
    if persist then
        local char = Browse.CharSettings()
        char.splitRatio = clamped
    end
    H.LayoutStackedPanes()
    return clamped
end

function H.BuildStackedPane(parent, kind, emptyText)
    local box = CreateFrame("Frame", nil, parent, _G.BackdropTemplateMixin and "BackdropTemplate" or nil)
    if box.SetBackdrop then
        Fn.GuardBackdrop(box)
        box:SetBackdrop({
            bgFile = "Interface\\Buttons\\WHITE8X8",
            edgeFile = "Interface\\Buttons\\WHITE8X8",
            tile = false,
            edgeSize = 1,
            insets = { left = 1, right = 1, top = 1, bottom = 1 },
        })
        box:SetBackdropColor(unpack(C.paneBg))
        box:SetBackdropBorderColor(unpack(C.paneBorder))
    end

    local hdr = CreateFrame("Frame", nil, box)
    hdr:SetPoint("TOPLEFT", box, "TOPLEFT", 1, -1)
    hdr:SetPoint("TOPRIGHT", box, "TOPRIGHT", -1, -1)
    hdr:SetHeight(PANE_HDR_H)
    local hdrBg = hdr:CreateTexture(nil, "BACKGROUND")
    hdrBg:SetAllPoints()
    hdrBg:SetColorTexture(0.145, 0.125, 0.100, 0.97)
    local hdrRule = hdr:CreateTexture(nil, "BORDER")
    hdrRule:SetPoint("BOTTOMLEFT")
    hdrRule:SetPoint("BOTTOMRIGHT")
    hdrRule:SetHeight(1)
    hdrRule:SetColorTexture(unpack(C.paneBorder))

    local baseTitle = (kind == "group") and "Groups" or "Players"
    local titleFS = Style.Label(hdr, baseTitle .. " (0)", "XiusLFGHeadingFont")
    titleFS:SetPoint("LEFT", hdr, "LEFT", 10, 0)
    titleFS:SetTextColor(1, 209 / 255, 0)

    local actSort = H.MakeSortHeader(hdr, kind, "activity", "Activity", 70, "Sort by activity.")
    actSort:SetPoint("LEFT", titleFS, "RIGHT", 12, 0)

    local foldBtn, foldLbl = MakeFlatButton(hdr, "-", 18, 18, C.paneBorder, { 1, 209 / 255, 0 })
    foldBtn:SetPoint("RIGHT", hdr, "RIGHT", -6, 0)

    local actHdr = Style.Label(hdr, "Actions", "XiusLFGHeadingFont")
    actHdr:SetPoint("RIGHT", foldBtn, "LEFT", -6, 0)
    actHdr:SetWidth(140)
    actHdr:SetJustifyH("CENTER")
    actHdr:SetTextColor(0.78, 0.73, 0.64)

    local lvlSort = H.MakeSortHeader(hdr, kind, "level", "Level", 48, "Sort by level.")
    lvlSort:SetPoint("RIGHT", actHdr, "LEFT", -6, 0)

    local compHdr = Style.Label(hdr, kind == "group" and "Composition" or "Roles", "XiusLFGHeadingFont")
    compHdr:SetPoint("RIGHT", lvlSort, "LEFT", -8, 0)
    compHdr:SetWidth(166)
    compHdr:SetJustifyH("CENTER")
    compHdr:SetTextColor(1, 0.82, 0)

    local scroll, content, slider = Style.CreateMinimalScroll(box, {
        width = SCROLL_W,
        gap = SCROLL_GAP,
        wheelStep = 64,
        wheelSpeed = 22,
    })
    scroll:SetPoint("TOPLEFT", hdr, "BOTTOMLEFT", 0, -2)
    scroll:SetPoint("BOTTOMRIGHT", box, "BOTTOMRIGHT", -SCROLL_RESERVE - 2, 2)

    local empty = Style.Label(scroll, emptyText, "XiusLFGTextFont")
    empty:SetPoint("TOP", scroll, "TOP", 0, -18)
    empty:SetTextColor(unpack(C.textMuted))
    empty:SetJustifyH("CENTER")

    local pane = {
        frame = box,
        header = hdr,
        titleFS = titleFS,
        kind = kind,
        collapsed = false,
        rows = {},
        sortButtons = { actSort, lvlSort },
        scroll = scroll,
        content = content,
        slider = slider,
        emptyLabel = empty,
        foldBtn = foldBtn,
        foldLbl = foldLbl,
    }

    foldBtn:SetScript("OnClick", function()
        pane.collapsed = not pane.collapsed
        foldLbl:SetText(pane.collapsed and "+" or "-")
        scroll:SetShown(not pane.collapsed)
        if pane.collapsed then
            slider:Hide()
            empty:Hide()
        elseif pane.lastEntries then
            H.LayoutRows(pane, pane.lastEntries, pane.lastHideGroupLevels)
        end
        H.LayoutStackedPanes()
    end)

    pane.GetWidth = function() return box:GetWidth() end
    pane.SetListings = function(_, entries, hiddenCount, hideGroupLevels)
        pane.lastEntries = entries
        pane.lastHideGroupLevels = hideGroupLevels
        local text = format("%s (%d)", baseTitle, #entries)
        if hiddenCount and hiddenCount > 0 then
            text = text .. format("  |cffff6050%d hidden|r", hiddenCount)
        end
        titleFS:SetText(text)
        Browse.UpdateSortIndicators(pane)
        if not pane.collapsed then
            H.LayoutRows(pane, entries, hideGroupLevels)
        end
    end

    return pane
end

function H.LayoutStackedPanes()
    local host = ui.stackHost
    if not host or not groupsPane or not playersPane then
        return
    end
    local w = Fn.Num(host:GetWidth()) or 760
    local h = Fn.Num(host:GetHeight()) or 480
    if w < 100 then w = 760 end
    if h < 100 then h = 480 end

    local mode = ui.feedMode or (Browse.CharSettings().feedMode) or "all"
    local gFrame = groupsPane.frame
    local pFrame = playersPane.frame
    local splitter = ui.splitter

    if mode == "group" then
        pFrame:Hide()
        if splitter then splitter:Hide() end
        gFrame:Show()
        gFrame:ClearAllPoints()
        gFrame:SetPoint("TOPLEFT", host, "TOPLEFT", 0, 0)
        gFrame:SetPoint("BOTTOMRIGHT", host, "BOTTOMRIGHT", 0, 0)
        gFrame:SetSize(w, h)
    elseif mode == "player" then
        gFrame:Hide()
        if splitter then splitter:Hide() end
        pFrame:Show()
        pFrame:ClearAllPoints()
        pFrame:SetPoint("TOPLEFT", host, "TOPLEFT", 0, 0)
        pFrame:SetPoint("BOTTOMRIGHT", host, "BOTTOMRIGHT", 0, 0)
        pFrame:SetSize(w, h)
    else
        gFrame:Show()
        pFrame:Show()
        local gH, pH
        local canSplit = not groupsPane.collapsed and not playersPane.collapsed
        if groupsPane.collapsed and not playersPane.collapsed then
            gH = PANE_HDR_H + 2
            pH = max(MIN_PANE_H, h - gH - STACK_GAP)
        elseif playersPane.collapsed and not groupsPane.collapsed then
            pH = PANE_HDR_H + 2
            gH = max(MIN_PANE_H, h - pH - STACK_GAP)
        else
            local availH = max(1, h - STACK_GAP)
            local saved = ui.splitRatio or Browse.CharSettings().splitRatio or 0.50
            local ratio = H.ClampSplitRatio(saved, availH)
            ui.splitRatio = ratio
            gH = max(MIN_PANE_H, floor(availH * ratio + 0.5))
            if availH - gH < MIN_PANE_H then
                gH = max(60, availH - MIN_PANE_H)
            end
            pH = max(60, availH - gH)
        end
        gFrame:ClearAllPoints()
        gFrame:SetPoint("TOPLEFT", host, "TOPLEFT", 0, 0)
        gFrame:SetPoint("TOPRIGHT", host, "TOPRIGHT", 0, 0)
        gFrame:SetHeight(gH)

        if splitter then
            splitter:SetShown(canSplit)
            if canSplit then
                splitter:ClearAllPoints()
                splitter:SetPoint("TOPLEFT", gFrame, "BOTTOMLEFT", 0, 0)
                splitter:SetPoint("TOPRIGHT", gFrame, "BOTTOMRIGHT", 0, 0)
                splitter:SetHeight(STACK_GAP)
            end
        end

        pFrame:ClearAllPoints()
        pFrame:SetPoint("TOPLEFT", gFrame, "BOTTOMLEFT", 0, -STACK_GAP)
        pFrame:SetPoint("BOTTOMRIGHT", host, "BOTTOMRIGHT", 0, 0)
        pFrame:SetHeight(pH)
    end

    if gFrame:IsShown() and not groupsPane.collapsed and groupsPane.lastEntries then
        H.LayoutRows(groupsPane, groupsPane.lastEntries, groupsPane.lastHideGroupLevels)
    end
    if pFrame:IsShown() and not playersPane.collapsed and playersPane.lastEntries then
        H.LayoutRows(playersPane, playersPane.lastEntries, playersPane.lastHideGroupLevels)
    end
end

function H.LayoutBody(parent, sidebar)
    local feedWrap = CreateFrame("Frame", nil, parent)
    feedWrap:SetPoint("TOPLEFT", sidebar, "TOPRIGHT", 0, 0)
    feedWrap:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", 0, FOOTER_H)
    parent.body = feedWrap
    ui.feedWrap = feedWrap

    -- Top feed segmented toggle bar ([All | Groups | Players] + Refresh)
    local topBar = CreateFrame("Frame", nil, feedWrap)
    topBar:SetPoint("TOPLEFT", feedWrap, "TOPLEFT", 0, 0)
    topBar:SetPoint("TOPRIGHT", feedWrap, "TOPRIGHT", 0, 0)
    topBar:SetHeight(FEED_BAR_H)
    topBar:SetFrameLevel((Fn.Num(parent:GetFrameLevel()) or 10) + 8)
    topBar:EnableMouse(true)
    topBar:RegisterForDrag("LeftButton")
    topBar:SetScript("OnDragStart", function()
        local finder = parentFrame or _G.LFGParentFrame
        if finder and not Fn.InCombatLocked() then
            pcall(finder.SetMovable, finder, true)
            pcall(finder.SetClampedToScreen, finder, true)
            pcall(finder.StartMoving, finder)
        end
    end)
    topBar:SetScript("OnDragStop", function()
        local finder = parentFrame or _G.LFGParentFrame
        if finder and not Fn.InCombatLocked() then
            pcall(finder.StopMovingOrSizing, finder)
        end
    end)
    local tbBg = topBar:CreateTexture(nil, "BACKGROUND")
    tbBg:SetAllPoints()
    tbBg:SetColorTexture(0.145, 0.125, 0.100, 0.96)
    local tbRule = topBar:CreateTexture(nil, "BORDER")
    tbRule:SetPoint("BOTTOMLEFT")
    tbRule:SetPoint("BOTTOMRIGHT")
    tbRule:SetHeight(1)
    tbRule:SetColorTexture(unpack(C.paneBorder))

    ui.feedSegBtns = {}
    local segSpecs = {
        { key = "all", text = "All", width = 56 },
        { key = "group", text = "Groups", width = 72 },
        { key = "player", text = "Players", width = 72 },
    }
    local sx = 10
    for i = 1, #segSpecs do
        local s = segSpecs[i]
        local btn, lbl, edges = Style.CreateXiusSubTab(topBar, s.text, s.width, 22)
        btn:SetPoint("LEFT", topBar, "LEFT", sx, 0)
        btn:SetFrameLevel(topBar:GetFrameLevel() + 4)
        btn:EnableMouse(true)
        btn:SetScript("OnClick", function()
            H.SetFeedMode(s.key)
        end)
        ui.feedSegBtns[s.key] = { btn = btn, lbl = lbl, edges = edges }
        sx = sx + s.width + 4
    end

    local closeReserve = (ns.Shell and ns.Shell.CLOSE_RESERVE) or 30
    local refreshBtn = Style.CreateBlizzardButton(topBar, "Refresh", 76, 22)
    Style.FitButtonWidth(refreshBtn, 76, 22)
    refreshBtn:SetPoint("RIGHT", topBar, "RIGHT", -(closeReserve + 6), 0)
    refreshBtn:SetFrameLevel(topBar:GetFrameLevel() + 4)
    refreshBtn:EnableMouse(true)
    refreshBtn:SetScript("OnClick", function()
        if browseHost and browseHost.RefreshButton and browseHost.RefreshButton.Click then
            pcall(browseHost.RefreshButton.Click, browseHost.RefreshButton)
        end
        Browse.Refresh(true)
    end)
    ui.refreshBtn = refreshBtn

    -- Stacked container holding Groups (top), draggable splitter, and Players (bottom)
    local stackHost = CreateFrame("Frame", nil, feedWrap)
    stackHost:SetPoint("TOPLEFT", topBar, "BOTTOMLEFT", 6, -6)
    stackHost:SetPoint("BOTTOMRIGHT", feedWrap, "BOTTOMRIGHT", -6, 6)
    ui.stackHost = stackHost

    -- Interactive 10px vertical splitter bar centered over a crisp 2px bronze divider
    local splitter = CreateFrame("Frame", nil, stackHost)
    splitter:SetHeight(STACK_GAP)
    splitter:SetFrameLevel((Fn.Num(stackHost:GetFrameLevel()) or 10) + 12)
    splitter:EnableMouse(true)
    local line = splitter:CreateTexture(nil, "ARTWORK")
    line:SetHeight(2)
    line:SetPoint("LEFT", splitter, "LEFT", 2, 0)
    line:SetPoint("RIGHT", splitter, "RIGHT", -2, 0)
    line:SetColorTexture(unpack(C.headerRule))
    local grip = splitter:CreateTexture(nil, "OVERLAY")
    grip:SetSize(36, 2)
    grip:SetPoint("CENTER", splitter, "CENTER", 0, 0)
    grip:SetColorTexture(0.85, 0.70, 0.36, 0.85)

    local draggingSplit = false
    local function StopSplitDrag()
        if not draggingSplit then
            return
        end
        draggingSplit = false
        splitter:SetScript("OnUpdate", nil)
        line:SetColorTexture(unpack(C.headerRule))
        grip:SetColorTexture(0.85, 0.70, 0.36, 0.85)
        if ui.splitRatio then
            Browse.CharSettings().splitRatio = ui.splitRatio
        end
    end
    splitter:SetScript("OnEnter", function()
        line:SetColorTexture(1, 209 / 255, 0, 0.95)
        grip:SetColorTexture(1, 0.92, 0.55, 1)
    end)
    splitter:SetScript("OnLeave", function()
        if not draggingSplit then
            line:SetColorTexture(unpack(C.headerRule))
            grip:SetColorTexture(0.85, 0.70, 0.36, 0.85)
        end
    end)
    splitter:SetScript("OnMouseDown", function(_, button)
        if button ~= "LeftButton" or Fn.InCombatLocked() then
            return
        end
        draggingSplit = true
        line:SetColorTexture(1, 209 / 255, 0, 1)
        grip:SetColorTexture(1, 0.95, 0.65, 1)
        splitter:SetScript("OnUpdate", function()
            if Fn.InCombatLocked() or not _G.GetCursorPosition then
                StopSplitDrag()
                return
            end
            local _, cy = _G.GetCursorPosition()
            local scale = Fn.Num(stackHost:GetEffectiveScale()) or 1
            local top = Fn.Num(stackHost:GetTop())
            local h = Fn.Num(stackHost:GetHeight())
            if not (cy and top and h and h > STACK_GAP and scale > 0) then
                return
            end
            local availH = h - STACK_GAP
            local rawG = top - (cy / scale)
            H.SetSplitRatio(rawG / availH, false)
        end)
    end)
    splitter:SetScript("OnMouseUp", StopSplitDrag)
    splitter:SetScript("OnHide", StopSplitDrag)
    ui.splitter = splitter
    ui.SetSplitRatio = H.SetSplitRatio

    groupsPane = H.BuildStackedPane(stackHost, "group", "No matching groups")
    playersPane = H.BuildStackedPane(stackHost, "player", "No matching players")
    ui.groupsPane = groupsPane
    ui.playersPane = playersPane
    ui.feedPane = groupsPane

    stackHost:SetScript("OnSizeChanged", H.LayoutStackedPanes)
    H.LayoutStackedPanes()
end

---------------------------------------------------------------------------
-- Header gradient & panel lifecycle
---------------------------------------------------------------------------

function H.UpdateHeaderGradient()
end

function H.OnBrowsePanelShow()
    local finder = parentFrame or _G.LFGParentFrame
    if ns.Shell and ns.Shell.Ensure and finder then
        ns.Shell.Ensure(finder)
        ns.Shell.SyncActiveTab(finder)
    end
    H.SyncFinderSize()
    local char = Browse.CharSettings()
    H.SetSidebarCollapsed(char.sidebarCollapsed == true)
    H.SetFeedMode(char.feedMode or "all")
    H.LayoutFooterButtons()
    Browse.Refresh(true)
    Browse.SyncSidePanels()
end

function H.OnBrowsePanelHide()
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

    local shellH = (ns.Shell and ns.Shell.HEADER_H) or 0
    local panel = CreateFrame("Frame", "XiusLFGBrowsePanel", host)
    panel:SetFrameLevel((Fn.Num(host:GetFrameLevel()) or 1) + 10)
    panel:EnableMouse(true)
    panel:Hide()
    panel:SetPoint("TOPLEFT", host, "TOPLEFT", 3, -(shellH + 3))
    panel:SetPoint("BOTTOMRIGHT", host, "BOTTOMRIGHT", -3, 3)

    local backing = panel:CreateTexture(nil, "BACKGROUND")
    backing:SetAllPoints()
    backing:SetColorTexture(unpack(C.paneBg))

    local sidebar = H.BuildFilterTray(panel)
    H.BuildPlaystyleDropdown(ui.sidebarBody or panel)
    H.LayoutBody(panel, sidebar)
    H.BuildFooter(panel)
    H.LayoutFooterButtons()

    panel:SetScript("OnShow", H.OnBrowsePanelShow)
    panel:SetScript("OnHide", H.OnBrowsePanelHide)
    panel:SetScript("OnSizeChanged", function()
        H.LayoutPlaystyleFilter()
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
    if ns.Shell and ns.Shell.Ensure then
        ns.Shell.Ensure(finder)
    end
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

    local groups, players, hiddenGroups, hiddenPlayers = H.FilterListings(all)
    local char = Browse.CharSettings()
    local hideGroupLevels = H.GetBrowseCategory() == 114
    Browse.SortListings(groups, char.listingSort.group, "activity", { hideLevel = hideGroupLevels })
    Browse.SortListings(players, char.listingSort.player, "activity", { playersOnly = true })

    if groupsPane then
        groupsPane:SetListings(groups, hiddenGroups, hideGroupLevels)
    end
    if playersPane then
        playersPane:SetListings(players, hiddenPlayers, false)
    end
    if H.LayoutStackedPanes then
        H.LayoutStackedPanes()
    end

    local hiddenTotal = Filters.GetHiddenListingCount()
    local unread = Fn.GetChatUnreadCount and Fn.GetChatUnreadCount() or 0
    if footerLabel then
        local txt = format("%d %s · %d %s",
            #groups, #groups == 1 and "group" or "groups",
            #players, #players == 1 and "player" or "players")
        if hiddenTotal > 0 then
            txt = txt .. format(" (%d hidden)", hiddenTotal)
        end
        if unread > 0 then
            txt = txt .. format(" · %d unread", unread)
        end
        footerLabel:SetText(txt)
    end

    H.LayoutFooterButtons()
    H.RefreshSidebarToggles()
    Browse.UpdateClassButtons()
    H.UpdateClearButton()
    H.UpdatePlaystyleText()

    if minLevelEdit and not minLevelEdit:HasFocus() then
        minLevelEdit:SetText(char.minLevel and tostring(char.minLevel) or "")
    end
    if maxLevelEdit and not maxLevelEdit:HasFocus() then
        maxLevelEdit:SetText(char.maxLevel and tostring(char.maxLevel) or "")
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
    if ns.Chat and ns.Chat.UI and ns.Chat.UI.Toggle then
        ns.Chat.UI.Toggle()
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
