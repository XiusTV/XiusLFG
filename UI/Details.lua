--[[
    Xius LFG — Listing details side panel (floating note card, roster, chat bubbles).
]]

local addonName, ns = ...

local Details = ns.Details
local Style = ns.Style
local Fn = ns.Fn
local Const = ns.Const
local Whispers = ns.Whispers

local C = Style.COLORS

local type = type
local ipairs = ipairs
local pairs = pairs
local pcall = pcall
local tostring = tostring
local unpack = unpack
local format = string.format
local concat = table.concat
local floor = math.floor
local ceil = math.ceil
local max = math.max
local min = math.min

local DETAIL_W = 328
local DETAIL_H = 420
local NOTE_INSET, NOTE_PAD, NOTE_OVERLAP = 8, 10, 8
local NOTE_TEXT_TOP, NOTE_MAX_H, NOTE_SHADOW_H = 29, 100, 10
local ROSTER_ROW_H = 19
local MAX_GROUP_ROSTER_H = 5 * ROSTER_ROW_H -- 95
local MAX_SOLO_ROSTER_H = 150
local REPLY_H = 42
local REPLY_INSET = 14
local REPLY_SCROLL_RESERVE = REPLY_H + REPLY_INSET + 8
local BUBBLE_R, BUBBLE_PAD_X, BUBBLE_PAD_Y = 9, 10, 6
local LEADER_CROWN = "|TInterface\\GroupFrame\\UI-Group-LeaderIcon:14:14|t "
local PROXIMITY_COLORS = Style.PROXIMITY_COLORS

local ROLE_ATLAS_SUFFIX = {
    TANK = "tank",
    HEALER = "heal",
    DAMAGER = "dps",
}

local panel
local noteCard
local currentEntry
local detached = false
local mode = "full" -- full | info | hidden
local layoutHeight
local resizeHandle
local bubbles = {}
local visibleBubbles = 0

local function OptionsDetach()
    return Fn.OptionsDB().keepDetailsOpen and true or false
end

local function IsEffectivelyDetached()
    return detached or OptionsDetach()
end

local function ResolveMode()
    if not Fn.IsFeatureEnabled("detailsPanel") then
        return "hidden"
    end
    if Fn.OptionsDB().detailsPanelInfoOnly then
        return "info"
    end
    return "full"
end

local function SendTell(target, text)
    if ns.Requests and ns.Requests.SendWhisper then
        local ok = ns.Requests.SendWhisper(target, text, currentEntry)
        if ok and Whispers and Whispers.RecordOutgoing then
            Whispers.RecordOutgoing(target, text, currentEntry)
        end
        return
    end
    target = Fn.Text(target)
    text = Fn.Text(text)
    if not target or not text then
        return
    end
    if _G.C_ChatInfo and _G.C_ChatInfo.InChatMessagingLockdown then
        local ok, locked = pcall(_G.C_ChatInfo.InChatMessagingLockdown)
        if ok and locked then
            Fn.Print("Chat is restricted.")
            return
        end
    end
    local send = (_G.C_ChatInfo and _G.C_ChatInfo.SendChatMessage) or _G.SendChatMessage
    if type(send) == "function" then
        pcall(send, text, "WHISPER", nil, target)
        if Whispers and Whispers.RecordOutgoing then
            Whispers.RecordOutgoing(target, text, currentEntry)
        end
    end
end

local function RoleGlyphMarkup(roles)
    if type(roles) ~= "table" then
        return ""
    end
    local out = ""
    for _, key in ipairs({ "TANK", "HEALER", "DAMAGER" }) do
        if roles[key] then
            local suffix = ROLE_ATLAS_SUFFIX[key]
            local atlas = suffix and ("groupfinder-icon-role-micro-" .. suffix)
            if atlas and Style.HasAtlas(atlas) then
                out = out .. format("|A:%s:14:14:0:0|a", atlas)
            else
                local short = key == "TANK" and "T" or key == "HEALER" and "H" or "D"
                out = out .. short
            end
        end
    end
    return out
end

local function EntryNoteText(entry)
    if type(entry) ~= "table" then
        return nil
    end
    if ns.Filters and ns.Filters.GetListingNote then
        return ns.Filters.GetListingNote(entry)
    end
    return Fn.Text(entry.listingComment) or Fn.Text(entry.comment)
end

local function EntryTargetName(entry)
    if type(entry) ~= "table" then
        return nil
    end
    return Fn.Text(entry.name) or (entry.leader and Fn.Text(entry.leader.name))
end

local function EntryConversationId(entry)
    if type(entry) ~= "table" then
        return nil
    end
    if entry.conversationID ~= nil then
        return entry.conversationID
    end
    if type(entry.id) == "string" and entry.id:sub(1, 8) == "whisper:" then
        return entry.id
    end
    local target = EntryTargetName(entry)
    if target and Whispers and Whispers.ContactId then
        local cid = Whispers.ContactId(target)
        if cid then
            return cid
        end
    end
    return entry.id
end

local function ActivitySummary(entry)
    local activities = entry and entry.activities
    local count = type(activities) == "table" and #activities or 0
    if count > 1 then
        return format("%s +%d more", activities[1], count - 1)
    elseif count == 1 then
        return activities[1]
    end
    return Fn.Text(entry and entry.activity) or ""
end

---------------------------------------------------------------------------
-- Floating note card
---------------------------------------------------------------------------

local function EnsureNoteCard(drawer)
    if noteCard then
        return noteCard
    end
    local card = Style.CreateSidePanel(drawer:GetParent(), nil)
    card:SetFrameLevel(max(1, drawer:GetFrameLevel() - 5))
    card:SetClampedToScreen(false)
    card:SetPoint("BOTTOMLEFT", drawer, "TOPLEFT", NOTE_INSET, -NOTE_OVERLAP)
    card:SetPoint("BOTTOMRIGHT", drawer, "TOPRIGHT", -NOTE_INSET, -NOTE_OVERLAP)

    local paper = card:CreateTexture(nil, "BACKGROUND", nil, 1)
    paper:SetAllPoints()
    paper:SetColorTexture(unpack(C.noteCardBg))

    local heading = Style.Label(card, "Note", "GameFontNormal")
    heading:SetPoint("TOPLEFT", NOTE_PAD, -8)
    heading:SetPoint("TOPRIGHT", -NOTE_PAD, -8)
    heading:SetHeight(16)
    heading:SetJustifyH("CENTER")
    heading:SetTextColor(1, 0.82, 0)

    local scroll, content = Style.CreateMinimalScroll(card, { width = 8, gap = 3, wheelStep = 28 })
    scroll:SetPoint("TOPLEFT", NOTE_PAD, -NOTE_TEXT_TOP)
    scroll:SetPoint("TOPRIGHT", -NOTE_PAD - 10, -NOTE_TEXT_TOP)

    local body = Style.Label(content, "", "XiusLFGTextFont")
    body:SetPoint("TOPLEFT")
    body:SetJustifyH("LEFT")
    body:SetJustifyV("TOP")
    body:SetWordWrap(true)
    body:SetNonSpaceWrap(true)
    body:SetTextColor(0.94, 0.88, 0.77)

    local shadow = card:CreateTexture(nil, "OVERLAY")
    shadow:SetPoint("BOTTOMLEFT", 3, NOTE_OVERLAP)
    shadow:SetPoint("BOTTOMRIGHT", -3, NOTE_OVERLAP)
    shadow:SetHeight(NOTE_SHADOW_H)
    Style.SetGradient(shadow, "VERTICAL", 0, 0, 0, 0.60, 0, 0, 0, 0)

    local storedText
    function card:RefreshNote(resetScroll)
        if not storedText or storedText == "" then
            self:Hide()
            return
        end
        local w = max(40, (drawer:GetWidth() or DETAIL_W) - 2 * NOTE_INSET - 2 * NOTE_PAD - 12)
        content:SetWidth(w)
        body:SetWidth(w)
        local contentH = max(16, ceil(body:GetStringHeight() or 16))
        local viewH = min(contentH, NOTE_MAX_H - NOTE_TEXT_TOP - NOTE_PAD)
        local exposedH = NOTE_TEXT_TOP + viewH + NOTE_PAD
        self:SetHeight(exposedH + NOTE_OVERLAP)
        scroll:SetHeight(viewH)
        self:SetShown(drawer:IsShown())
        scroll:UpdateRange(contentH, resetScroll)
    end

    function card:SetNote(text, resetScroll)
        local changed = storedText ~= text
        storedText = Fn.Text(text)
        body:SetText(storedText or "")
        self:RefreshNote(resetScroll or changed)
    end

    drawer:HookScript("OnShow", function() card:RefreshNote(false) end)
    drawer:HookScript("OnHide", function() card:Hide() end)

    noteCard = card
    return card
end

---------------------------------------------------------------------------
-- Roster rows
---------------------------------------------------------------------------

local function ShowMemberTooltip(row)
    local tt = _G.GameTooltip
    if not tt or not row.tooltipTitle then
        return
    end
    tt:SetOwner(row, "ANCHOR_CURSOR_RIGHT")
    local col = row.tooltipColor
    tt:SetText(row.tooltipTitle, col and col[1] or 1, col and col[2] or 1, col and col[3] or 1)
    tt:AddLine(row.areaName or "Location unavailable", 0.94, 0.89, 0.80, true)
    if row.proximity and row.proximity.label then
        local pCol = PROXIMITY_COLORS[row.proximity.status] or PROXIMITY_COLORS.unknown
        tt:AddLine(row.proximity.label, pCol[1], pCol[2], pCol[3], true)
    end
    tt:Show()
end

local function HideMemberTooltip(row)
    if _G.GameTooltip and _G.GameTooltip:IsOwned(row) then
        _G.GameTooltip:Hide()
    end
end

local function AcquireMemberRow(content, index)
    content.rows = content.rows or {}
    local row = content.rows[index]
    if row then
        return row
    end
    row = CreateFrame("Frame", nil, content)
    row:SetHeight(ROSTER_ROW_H)
    row:EnableMouse(true)
    row:SetScript("OnEnter", ShowMemberTooltip)
    row:SetScript("OnLeave", HideMemberTooltip)
    row:SetScript("OnHide", HideMemberTooltip)

    row.name = Style.Label(row, "", "XiusLFGTextFont")
    row.name:SetPoint("LEFT")
    row.name:SetJustifyH("LEFT")
    row.name:SetWordWrap(false)
    row.name:SetMaxLines(1)

    row.details = Style.Label(row, "", "XiusLFGTextFont")
    row.details:SetPoint("LEFT", row.name, "RIGHT", 5, 0)
    row.details:SetJustifyH("LEFT")
    row.details:SetWordWrap(false)
    row.details:SetMaxLines(1)

    row.location = Style.Label(row, "", "XiusLFGListingActivityFont")
    row.location:SetPoint("RIGHT")
    row.location:SetJustifyH("RIGHT")
    row.location:SetWordWrap(false)
    row.location:SetMaxLines(1)
    row.location:SetTextColor(unpack(C.textMuted))

    row.proximityDot = row:CreateTexture(nil, "ARTWORK")
    row.proximityDot:SetSize(8, 8)
    row.proximityDot:SetPoint("RIGHT", row.location, "LEFT", -4, 0)
    if Style.HasAtlas("CircleMask") then
        row.proximityDot:SetAtlas("CircleMask", false, "TRILINEAR")
    else
        row.proximityDot:SetColorTexture(1, 1, 1, 1)
    end
    Style.Smooth(row.proximityDot)
    row.proximityDot:Hide()

    content.rows[index] = row
    return row
end

local function RefreshRoster(f, entry, width)
    local content = f.rosterContent
    local list = {}
    if type(entry.members) == "table" and #entry.members > 0 then
        for _, m in ipairs(entry.members) do
            if type(m) == "table" and Fn.Text(m.name) then
                list[#list + 1] = m
            end
        end
    elseif type(entry.leader) == "table" then
        list[1] = entry.leader
    elseif Fn.Text(entry.name) then
        list[1] = {
            name = entry.name,
            level = entry.level,
            class = entry.class,
            roles = entry.roles,
            areaName = entry.areaName,
            isLeader = true,
        }
    end

    local y = 0
    local w = max(120, width)
    content:SetWidth(w)
    for i, m in ipairs(list) do
        local row = AcquireMemberRow(content, i)
        local r, g, b = Style.ClassColorRGB(m.class)
        local mName = Fn.Text(m.name) or "?"
        row.name:SetText((m.isLeader and LEADER_CROWN or "") .. mName)
        row.name:SetTextColor(r, g, b)

        local lvl = Fn.Num(m.level) or (m.isLeader and Fn.Num(entry.level))
        local roleGlyph = RoleGlyphMarkup(m.roles)
        local det = ""
        if lvl and roleGlyph ~= "" then
            det = format("%d %s", lvl, roleGlyph)
        elseif lvl then
            det = tostring(lvl)
        elseif roleGlyph ~= "" then
            det = roleGlyph
        end
        row.details:SetText(det)
        row.details:SetTextColor(r, g, b)
        row.details:SetShown(det ~= "")
        local detW = det ~= "" and (ceil(row.details:GetUnboundedStringWidth() or 24) + 5) or 0
        row.details:SetWidth(max(1, detW))

        local area = Fn.Text(m.areaName)
        local prox = ns.Proximity and ns.Proximity.Get
            and ns.Proximity.Get(area, entry.activityIDs, entry.activities or { entry.activity })
        row.areaName = area
        row.proximity = prox
        row.tooltipTitle = det ~= "" and (mName .. "  " .. det) or mName
        row.tooltipColor = { r, g, b }

        row.location:SetText(area or "")
        row.location:SetShown(area ~= nil)
        local locW = area and min(floor(w * 0.44), ceil(row.location:GetUnboundedStringWidth() or 0)) or 0
        row.location:SetWidth(max(1, locW))

        local dotW = 0
        if area and prox then
            local pCol = PROXIMITY_COLORS[prox.status] or PROXIMITY_COLORS.unknown
            row.proximityDot:SetVertexColor(pCol[1], pCol[2], pCol[3], 1)
            row.proximityDot:Show()
            dotW = 12
        else
            row.proximityDot:Hide()
        end

        local availNameW = max(24, w - detW - (locW > 0 and (locW + 10 + dotW) or 0))
        local naturalNameW = ceil(row.name:GetUnboundedStringWidth() or 60)
        row.name:SetWidth(min(availNameW, naturalNameW))

        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -y)
        row:SetWidth(w)
        row:Show()
        if _G.GameTooltip and _G.GameTooltip:IsOwned(row) then
            ShowMemberTooltip(row)
        end
        y = y + ROSTER_ROW_H
    end
    for i = #list + 1, #(content.rows or {}) do
        content.rows[i]:Hide()
    end

    local playstyle = Fn.Text(entry.playstyle)
    if playstyle then
        f.playstyle:SetText("|cffffd100Playstyle:|r " .. playstyle)
        f.playstyle:Show()
    else
        f.playstyle:SetText("")
        f.playstyle:Hide()
    end

    return max(ROSTER_ROW_H, y)
end

---------------------------------------------------------------------------
-- Rounded chat message bubbles
---------------------------------------------------------------------------

local function MakeMessageBubble(parent)
    local bubble = CreateFrame("Frame", nil, parent)
    local fills = {}
    local function Fill()
        local tex = bubble:CreateTexture(nil, "BACKGROUND")
        fills[#fills + 1] = tex
        return tex
    end

    local center = Fill()
    center:SetColorTexture(1, 1, 1, 1)
    center:SetPoint("TOPLEFT", BUBBLE_R, 0)
    center:SetPoint("BOTTOMRIGHT", -BUBBLE_R, 0)

    local sides = Fill()
    sides:SetColorTexture(1, 1, 1, 1)
    sides:SetPoint("TOPLEFT", 0, -BUBBLE_R)
    sides:SetPoint("BOTTOMRIGHT", 0, BUBBLE_R)

    local hasCircle = Style.HasAtlas("CircleMask")
    for _, pt in ipairs({ "TOPLEFT", "TOPRIGHT", "BOTTOMLEFT", "BOTTOMRIGHT" }) do
        local corner = Fill()
        if hasCircle then
            corner:SetAtlas("CircleMask", false)
        else
            corner:SetColorTexture(1, 1, 1, 1)
        end
        corner:SetSize(BUBBLE_R * 2, BUBBLE_R * 2)
        corner:SetPoint(pt)
    end

    bubble.fills = fills
    bubble.label = Style.Label(bubble, "", "XiusLFGTextFont")
    bubble.label:SetPoint("TOPLEFT", BUBBLE_PAD_X, -BUBBLE_PAD_Y)
    bubble.label:SetJustifyH("LEFT")
    bubble.label:SetJustifyV("TOP")
    bubble.label:SetWordWrap(true)
    bubble.label:SetNonSpaceWrap(true)
    bubble.label:SetTextColor(1, 1, 1)
    return bubble
end

local function LayoutBubble(bubble, msg, maxTextW, y)
    local body = Fn.Text(msg.body) or ""
    bubble.label:SetText(body)
    local naturalW = ceil(bubble.label:GetUnboundedStringWidth() or 40)
    local textW = max(12, min(maxTextW, naturalW))
    bubble.label:SetWidth(textW)
    local h = max(16, ceil(bubble.label:GetStringHeight() or 16)) + BUBBLE_PAD_Y * 2
    bubble:SetSize(textW + BUBBLE_PAD_X * 2, h)

    bubble:ClearAllPoints()
    if msg.incoming then
        bubble:SetPoint("TOPLEFT", 2, -y)
    else
        bubble:SetPoint("TOPRIGHT", -2, -y)
    end

    local col = msg.incoming and C.bubbleIncoming or C.bubbleOutgoing
    for _, fill in ipairs(bubble.fills) do
        fill:SetVertexColor(col[1], col[2], col[3])
    end
    return h
end

local function RefreshChatLog(f, entry, scrollToBottom)
    local id = EntryConversationId(entry)
    local target = EntryTargetName(entry)
    local messages = (Whispers and Whispers.GetMessages and Whispers.GetMessages(id, target)) or {}
    local viewW = max(120, (f.chatScroll:GetWidth() or (f:GetWidth() - 32)))
    f.chatContent:SetWidth(viewW)

    local maxTextW = max(40, floor(viewW * 0.80) - BUBBLE_PAD_X * 2)
    local y = 4
    local prevIncoming

    for i, msg in ipairs(messages) do
        if type(msg) == "table" and Fn.Text(msg.body) then
            if i > 1 then
                y = y + (prevIncoming == msg.incoming and 4 or 9)
            end
            local b = bubbles[i]
            if not b then
                b = MakeMessageBubble(f.chatContent)
                bubbles[i] = b
            end
            y = y + LayoutBubble(b, msg, maxTextW, y)
            b:Show()
            prevIncoming = msg.incoming
        end
    end
    for i = #messages + 1, visibleBubbles do
        if bubbles[i] then
            bubbles[i]:Hide()
        end
    end
    visibleBubbles = max(visibleBubbles, #messages)

    f.emptyChat:SetShown(#messages == 0)
    local totalH = #messages == 0 and 40 or (y + 6)
    f.chatScroll:UpdateRange(totalH, false, scrollToBottom and #messages > 0)
end

---------------------------------------------------------------------------
-- Layout & resize
---------------------------------------------------------------------------

local function ApplyLayout(f)
    if not f then
        return
    end
    local showChat = mode == "full"
    f.chatDivider:SetShown(showChat)
    f.chatScroll:SetShown(showChat)
    f.replyBox:SetShown(showChat)
    if not showChat then
        f.chatSlider:Hide()
        f.topShade:Hide()
    end

    local actH = f.activity:IsShown() and max(22, ceil(f.activity:GetStringHeight() or 22)) or 0
    local topY = actH > 0 and (-42 - actH - 10) or -48

    local rosterContentH = f.lastRosterHeight or 40
    local isGroup = currentEntry and currentEntry.isGroup
    local cap = isGroup and MAX_GROUP_ROSTER_H or MAX_SOLO_ROSTER_H
    local availH = (f:GetHeight() or DETAIL_H) + topY
    local playstyleH = f.playstyle:IsShown() and 22 or 0

    if showChat then
        local maxRosterRoom = max(ROSTER_ROW_H, availH - REPLY_SCROLL_RESERVE - playstyleH - 80)
        local rosterViewH = min(rosterContentH, cap, maxRosterRoom)
        f.rosterScroll:ClearAllPoints()
        f.rosterScroll:SetPoint("TOPLEFT", f, "TOPLEFT", 11, topY)
        f.rosterScroll:SetPoint("TOPRIGHT", f, "TOPRIGHT", -22, topY)
        f.rosterScroll:SetHeight(max(ROSTER_ROW_H, rosterViewH))
        f.rosterScroll:UpdateRange(rosterContentH, false)

        local anchor = f.rosterScroll
        if f.playstyle:IsShown() then
            f.playstyle:ClearAllPoints()
            f.playstyle:SetPoint("TOPLEFT", f.rosterScroll, "BOTTOMLEFT", 0, -6)
            f.playstyle:SetPoint("TOPRIGHT", f.rosterScroll, "BOTTOMRIGHT", 0, -6)
            anchor = f.playstyle
        end

        f.chatDivider:ClearAllPoints()
        f.chatDivider:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 4, -8)
        f.chatDivider:SetPoint("TOPRIGHT", anchor, "BOTTOMRIGHT", -4, -8)

        f.chatScroll:ClearAllPoints()
        f.chatScroll:SetPoint("TOPLEFT", f.chatDivider, "BOTTOMLEFT", -4, -6)
        f.chatScroll:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -22, REPLY_SCROLL_RESERVE)
    else
        local maxInfoRoom = layoutHeight and (layoutHeight + topY - playstyleH - 16) or cap
        local rosterViewH = min(rosterContentH, max(ROSTER_ROW_H, maxInfoRoom))
        f.rosterScroll:ClearAllPoints()
        f.rosterScroll:SetPoint("TOPLEFT", f, "TOPLEFT", 11, topY)
        f.rosterScroll:SetPoint("TOPRIGHT", f, "TOPRIGHT", -22, topY)
        f.rosterScroll:SetHeight(max(ROSTER_ROW_H, rosterViewH))
        f.rosterScroll:UpdateRange(rosterContentH, false)

        if f.playstyle:IsShown() then
            f.playstyle:ClearAllPoints()
            f.playstyle:SetPoint("TOPLEFT", f.rosterScroll, "BOTTOMLEFT", 0, -6)
            f.playstyle:SetPoint("TOPRIGHT", f.rosterScroll, "BOTTOMRIGHT", 0, -6)
        end

        local compactH = max(84, -topY + rosterViewH + playstyleH + 14)
        f:SetHeight(compactH)
    end

    if resizeHandle then
        resizeHandle:SetShown(IsEffectivelyDetached() and showChat)
    end
end

local function EnsureResizeHandle(f)
    if resizeHandle then
        return resizeHandle
    end
    if not f then
        return nil
    end
    local h = CreateFrame("Frame", nil, f)
    h:SetPoint("BOTTOMRIGHT", 3, -3)
    h:SetSize(16, 16)
    h:SetFrameLevel(f:GetFrameLevel() + 15)
    h:EnableMouse(true)
    h:RegisterForDrag("LeftButton")

    local cursorShown = false
    local function ClearCursor()
        if cursorShown then
            _G.SetCursor(nil)
            cursorShown = false
        end
    end
    h:SetScript("OnEnter", function()
        if IsEffectivelyDetached() then
            _G.SetCursor("UI_RESIZE_CURSOR")
            cursorShown = true
        end
    end)
    h:SetScript("OnLeave", ClearCursor)
    h:SetScript("OnHide", ClearCursor)
    h:SetScript("OnDragStart", function(_, btn)
        if btn ~= "LeftButton" or not IsEffectivelyDetached() then
            return
        end
        if f.SetResizeBounds then
            pcall(f.SetResizeBounds, f, 260, 320, 640, 900)
        end
        f:StartSizing("BOTTOMRIGHT", true)
    end)
    h:SetScript("OnDragStop", function()
        f:StopMovingOrSizing()
        ApplyLayout(f)
        if currentEntry and mode == "full" then
            RefreshChatLog(f, currentEntry, false)
        end
    end)
    h:Hide()
    resizeHandle = h
    return h
end

local function EnsurePanel()
    if panel then
        return panel
    end
    Style.EnsureFonts()

    local f = Style.CreateSidePanel(_G.UIParent, "XiusLFGDetailsPanel")
    f:SetSize(DETAIL_W, DETAIL_H)
    f:SetPoint("TOPLEFT", _G.UIParent, "TOPLEFT", 400, -180)
    f:SetFrameStrata("HIGH")
    f:Hide()
    f:SetMovable(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(self)
        if IsEffectivelyDetached() then
            self:StartMoving()
        end
    end)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)

    EnsureNoteCard(f)
    EnsureResizeHandle(f)

    local close = Style.CreateCloseButton(f)
    close:SetSize(32, 32)
    close:SetPoint("TOPRIGHT", -6, -6)
    close:SetScript("OnClick", function()
        Details.Hide()
    end)

    local title = Style.Label(f, "", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 11, -8)
    title:SetPoint("TOPRIGHT", -38, -8)
    title:SetHeight(24)
    title:SetJustifyH("LEFT")
    title:SetWordWrap(false)
    title:SetMaxLines(1)
    f.title = title

    local activity = Style.Label(f, "", "XiusLFGActivityTitleFont")
    activity:SetPoint("TOPLEFT", 11, -40)
    activity:SetPoint("TOPRIGHT", -14, -40)
    activity:SetJustifyH("LEFT")
    activity:SetWordWrap(true)
    activity:SetMaxLines(2)
    f.activity = activity

    local rosterScroll, rosterContent = Style.CreateMinimalScroll(f, {
        width = 8,
        gap = 3,
        wheelStep = 34,
    })
    f.rosterScroll = rosterScroll
    f.rosterContent = rosterContent

    local playstyle = Style.Label(f, "", "XiusLFGTextFont")
    playstyle:SetHeight(16)
    playstyle:SetJustifyH("LEFT")
    playstyle:SetWordWrap(false)
    playstyle:Hide()
    f.playstyle = playstyle

    local divider = f:CreateTexture(nil, "OVERLAY")
    divider:SetColorTexture(unpack(C.chatDivider))
    divider:SetHeight(Style.PixelSize(0.75, f, 1))
    f.chatDivider = divider

    local topShade = CreateFrame("Frame", nil, f)
    topShade:EnableMouse(false)
    topShade:SetHeight(14)
    local shadeTex = topShade:CreateTexture(nil, "OVERLAY")
    shadeTex:SetAllPoints()
    Style.SetGradient(shadeTex, "VERTICAL", C.window[1], C.window[2], C.window[3], 0, C.window[1], C.window[2], C.window[3], 1)
    topShade:Hide()
    f.topShade = topShade

    local chatScroll, chatContent, chatSlider = Style.CreateMinimalScroll(f, {
        width = 8,
        gap = 3,
        wheelStep = 34,
        onScroll = function(val)
            topShade:SetShown(mode == "full" and val > 0)
        end,
    })
    topShade:SetPoint("TOPLEFT", chatScroll, "TOPLEFT")
    topShade:SetPoint("TOPRIGHT", chatScroll, "TOPRIGHT")
    topShade:SetFrameLevel(chatContent:GetFrameLevel() + 3)
    f.chatScroll = chatScroll
    f.chatContent = chatContent
    f.chatSlider = chatSlider

    local emptyChat = Style.Label(chatContent, "No messages yet.", "XiusLFGTextFont")
    emptyChat:SetPoint("TOP", chatContent, "TOP", 0, -10)
    emptyChat:SetTextColor(unpack(C.textMuted))
    f.emptyChat = emptyChat

    -- Sleek reply composer
    local replyBox = CreateFrame("Frame", nil, f)
    replyBox:SetPoint("BOTTOMLEFT", REPLY_INSET, REPLY_INSET)
    replyBox:SetPoint("BOTTOMRIGHT", -REPLY_INSET, REPLY_INSET)
    replyBox:SetHeight(REPLY_H)
    replyBox:EnableMouse(true)

    local rBorder = replyBox:CreateTexture(nil, "BACKGROUND")
    rBorder:SetAllPoints()
    rBorder:SetColorTexture(unpack(C.inputBorder))
    local rFill = replyBox:CreateTexture(nil, "BORDER")
    rFill:SetPoint("TOPLEFT", 1, -1)
    rFill:SetPoint("BOTTOMRIGHT", -1, 1)
    rFill:SetColorTexture(unpack(C.inputBg))

    local inputScroll = CreateFrame("ScrollFrame", nil, replyBox)
    inputScroll:SetPoint("TOPLEFT", 8, -5)
    inputScroll:SetPoint("BOTTOMRIGHT", -8, 5)
    inputScroll:SetClipsChildren(true)

    local input = CreateFrame("EditBox", nil, inputScroll)
    input:SetSize(260, 28)
    input:SetPoint("TOPLEFT")
    input:SetFontObject(_G.XiusLFGTextFont or _G.GameFontHighlight)
    input:SetTextColor(1, 1, 1)
    input:SetMultiLine(true)
    input:SetAutoFocus(false)
    input:SetMaxBytes(255)
    inputScroll:SetScrollChild(input)

    local placeholder = Style.Label(replyBox, "Reply…", "XiusLFGTextFont")
    placeholder:SetPoint("TOPLEFT", 8, -5)
    placeholder:SetTextColor(unpack(C.textMuted))

    inputScroll:SetScript("OnSizeChanged", function(self)
        local w = max(40, self:GetWidth() or 240)
        input:SetWidth(w)
    end)
    replyBox:SetScript("OnMouseDown", function(_, btn)
        if btn == "LeftButton" and input:IsEnabled() then
            input:SetFocus()
        end
    end)
    input:SetScript("OnTextChanged", function(self)
        local text = self:GetText() or ""
        placeholder:SetShown(text == "")
    end)
    input:SetScript("OnEscapePressed", function(self)
        self:ClearFocus()
    end)
    input:SetScript("OnEnterPressed", function(self)
        local target = currentEntry and (Fn.Text(currentEntry.name) or (currentEntry.leader and Fn.Text(currentEntry.leader.name)))
        local body = (self:GetText() or ""):gsub("[\r\n]+", " ")
        SendTell(target, body)
        self:SetText("")
        self:ClearFocus()
        if currentEntry then
            RefreshChatLog(f, currentEntry, true)
        end
    end)

    f.replyBox = replyBox
    f.input = input

    f:SetScript("OnSizeChanged", function()
        if noteCard then
            noteCard:RefreshNote(false)
        end
        if currentEntry then
            local w = max(120, (f:GetWidth() or DETAIL_W) - 34)
            f.lastRosterHeight = RefreshRoster(f, currentEntry, w)
            ApplyLayout(f)
            if mode == "full" then
                RefreshChatLog(f, currentEntry, false)
            end
        end
    end)

    panel = f
    return f
end

local function SyncParenting()
    if Fn.InCombatLocked() then
        return
    end
    local f = EnsurePanel()
    local isDet = IsEffectivelyDetached()
    f:SetResizable(isDet and mode == "full")
    if isDet then
        if f:GetParent() ~= _G.UIParent then
            local l, t = Fn.Num(f:GetLeft()), Fn.Num(f:GetTop())
            local w, h = Fn.Num(f:GetWidth()) or DETAIL_W, Fn.Num(f:GetHeight()) or DETAIL_H
            f:SetParent(_G.UIParent)
            f:SetScale(1)
            f:ClearAllPoints()
            f:SetSize(w, h)
            if l and t then
                f:SetPoint("TOPLEFT", _G.UIParent, "BOTTOMLEFT", l, t)
            else
                f:SetPoint("TOPLEFT", _G.UIParent, "TOPLEFT", 400, -180)
            end
            if noteCard then
                noteCard:SetParent(_G.UIParent)
                noteCard:SetScale(1)
            end
        end
    else
        local anchor = ns.Browse and ns.Browse.GetDetailsAnchor and ns.Browse.GetDetailsAnchor()
        local targetParent = anchor or _G.UIParent
        if f:GetParent() ~= targetParent then
            f:SetParent(targetParent)
            f:SetScale(1)
            if noteCard then
                noteCard:SetParent(targetParent)
                noteCard:SetScale(1)
            end
        end
    end
end

---------------------------------------------------------------------------
-- Public API
---------------------------------------------------------------------------

function Details.GetFrame()
    return panel
end

function Details.IsInfoOnly()
    return mode == "info"
end

function Details.IsDetached()
    return IsEffectivelyDetached()
end

function Details.SetLayoutHeight(h, _reanchored)
    layoutHeight = Fn.Num(h)
    if panel and currentEntry then
        ApplyLayout(panel)
    end
end

function Details.SetDetached(value)
    detached = value and true or false
    if panel then
        SyncParenting()
        ApplyLayout(panel)
        if not IsEffectivelyDetached() and ns.Browse and ns.Browse.SyncSidePanels then
            ns.Browse.SyncSidePanels()
        end
    end
end

function Details.ApplySettings()
    mode = ResolveMode()
    if mode == "hidden" then
        Details.Hide()
        return
    end
    if panel then
        SyncParenting()
        ApplyLayout(panel)
    end
    if OptionsDetach() then
        Details.SetDetached(true)
    end
    if currentEntry then
        Details.Show(currentEntry)
    end
end

local function PopulatePanel(f, entry, scrollToBottom)
    if not f or not entry then
        return
    end
    local name = Fn.Text(entry.name) or (entry.leader and Fn.Text(entry.leader.name)) or Const.TITLE
    local classFile = entry.class or (entry.leader and entry.leader.class)
    local prefix = entry.isGroup and LEADER_CROWN or ""
    f.title:SetText(prefix .. name)
    f.title:SetTextColor(Style.ClassColorRGB(classFile))

    local act = ActivitySummary(entry)
    f.activity:SetText(act)
    f.activity:SetShown(act ~= "")

    if noteCard then
        noteCard:SetNote(EntryNoteText(entry), scrollToBottom)
    end

    local w = max(120, (f:GetWidth() or DETAIL_W) - 34)
    f.lastRosterHeight = RefreshRoster(f, entry, w)
    ApplyLayout(f)

    if mode == "full" then
        RefreshChatLog(f, entry, scrollToBottom)
        local id = EntryConversationId(entry)
        local target = EntryTargetName(entry)
        if Whispers and Whispers.MarkRead and id then
            Whispers.MarkRead(id, target)
        end
    end
end

function Details.Show(entry)
    if type(entry) ~= "table" then
        return
    end
    mode = ResolveMode()
    if mode == "hidden" then
        Details.Hide()
        return
    end
    local prevId = EntryConversationId(currentEntry)
    local nextId = EntryConversationId(entry)
    local isNew = prevId ~= nextId or not (panel and panel:IsShown())
    currentEntry = entry

    local f = EnsurePanel()
    SyncParenting()
    PopulatePanel(f, entry, isNew)
    f:Show()
    if noteCard then
        noteCard:RefreshNote(isNew)
    end
    if not IsEffectivelyDetached() and ns.Browse and ns.Browse.SyncSidePanels then
        ns.Browse.SyncSidePanels()
    end
end

function Details.Hide()
    currentEntry = nil
    if noteCard then
        noteCard:Hide()
    end
    if panel then
        panel:Hide()
    end
    if ns.Browse and ns.Browse.ClearSelection then
        ns.Browse.ClearSelection()
    elseif ns.Browse and ns.Browse.SyncSidePanels then
        ns.Browse.SyncSidePanels()
    end
end

function Details.Layout(host)
    if not host then
        return
    end
    local f = EnsurePanel()
    f:SetParent(host)
    f:ClearAllPoints()
    f:SetAllPoints(host)
    if noteCard then
        noteCard:SetParent(host)
    end
    ApplyLayout(f)
end

function Details.FocusReply()
    if panel and panel:IsShown() and mode == "full" and panel.input and panel.input:IsShown() then
        panel.input:SetFocus()
        return true
    end
    return false
end

function Details.RefreshSelection(entry)
    if entry and panel and panel:IsShown() then
        currentEntry = entry
        PopulatePanel(panel, entry, false)
    end
end

function Details.IsViewingName(name)
    if not (panel and panel:IsShown() and currentEntry and name) then
        return false
    end
    local curCid = EntryConversationId(currentEntry)
    local queryCid = Whispers and Whispers.ContactId and Whispers.ContactId(name)
    if curCid and queryCid and curCid == queryCid then
        return true
    end
    local target = EntryTargetName(currentEntry)
    return target ~= nil and Fn.NormalizeName(target) == Fn.NormalizeName(name)
end

function Details.OnWhisperUpdated(contactId, contactName)
    if not (panel and panel:IsShown() and currentEntry and mode == "full") then
        return
    end
    local curCid = EntryConversationId(currentEntry)
    local match = (contactId and curCid and contactId == curCid) or (contactName and Details.IsViewingName(contactName))
    if match then
        RefreshChatLog(panel, currentEntry, true)
        if Whispers and Whispers.MarkRead then
            Whispers.MarkRead(contactId, contactName)
        end
    end
end
