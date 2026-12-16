--[[
    Xius LFG — Whisper inbox (SavedVariablesPerCharacter: XiusLFGWhisperDB).
]]

local addonName, ns = ...

local Whispers = ns.Whispers
local Fn = ns.Fn
local Dungeons = ns.Dungeons

local type = type
local pairs = pairs
local ipairs = ipairs
local pcall = pcall
local tonumber = tonumber
local time = time
local format = string.format
local lower = string.lower
local gsub = string.gsub
local find = string.find
local insert = table.insert
local sort = table.sort
local CreateFrame = CreateFrame
local UIParent = UIParent

local frame
local enabled = true
local earlyQueue = {}

local LFG_HINTS = {
    "lfg", "lfm", "lf1m", "lf2m", "lf3m", "lf4m", "lf5m",
    "looking for", "need heal", "need tank", "need dps",
    "group for", "run ", "wtb run",
}

local INVITE_HINTS = {
    "^inv$", "^inv[%s%p]", "invite me", "inv me", "can i join", "group up",
}

local function DB()
    if type(_G.XiusLFGWhisperDB) ~= "table" then
        _G.XiusLFGWhisperDB = { contacts = {} }
    end
    local db = _G.XiusLFGWhisperDB
    if type(db.contacts) ~= "table" then
        db.contacts = {}
    end
    return db
end

local NormalizeName = Fn.NormalizeName

local function ContactId(name)
    local n = NormalizeName(name)
    if not n then
        return nil
    end
    return "whisper:" .. lower(n)
end

local function EnsureContact(name)
    local id = ContactId(name)
    if not id then
        return nil
    end
    local contacts = DB().contacts
    local c = contacts[id]
    if type(c) ~= "table" then
        c = {
            id = id,
            name = NormalizeName(name),
            messages = {},
            unread = 0,
            isLFG = false,
            listCleared = false,
            activity = nil,
            activities = nil,
            level = nil,
            class = nil,
            roles = nil,
            areaName = nil,
            comment = nil,
            incoming = true,
            order = time(),
        }
        contacts[id] = c
    elseif not c.name then
        c.name = NormalizeName(name)
    end
    return c
end

local function MessageLooksLFG(text)
    text = lower(Fn.Text(text) or "")
    if text == "" then
        return false
    end
    for _, hint in ipairs(INVITE_HINTS) do
        if find(text, hint) then
            return true
        end
    end
    for _, hint in ipairs(LFG_HINTS) do
        if find(text, hint, 1, true) then
            return true
        end
    end
    if find(text, "inv", 1, true) or find(text, "invite", 1, true) then
        return true
    end
    if Dungeons and Dungeons.GetByName then
        for word in gsub(text, "[%p]", " "):gmatch("%S+") do
            local rec = Dungeons.GetByName(word)
            if rec and rec.name then
                return true
            end
        end
        for chunk in gsub(text, "[^%a%d%s%'%-%.]", " "):gmatch("[^%s]+") do
            if #chunk >= 3 and Dungeons.GetByName(chunk) then
                return true
            end
        end
    end
    return false
end

local function InferActivity(text)
    text = Fn.Text(text)
    if not text or not Dungeons or not Dungeons.GetByName then
        return nil
    end
    local lowered = lower(text)
    for word in gsub(lowered, "[%p]", " "):gmatch("%S+") do
        local rec = Dungeons.GetByName(word)
        if rec and rec.name then
            return rec.name
        end
    end
    return nil
end

local function AppendMessage(contact, body, incoming)
    body = Fn.Text(body)
    if not contact or not body then
        return
    end
    contact.messages = contact.messages or {}
    insert(contact.messages, {
        body = body,
        incoming = incoming and true or false,
        time = time(),
    })
    while #contact.messages > 40 do
        table.remove(contact.messages, 1)
    end
    contact.comment = body
    contact.order = time()
    contact.incoming = incoming and true or false
end

local function SaveWhisper(sender, body, incoming)
    local id = ContactId(sender)
    local existing = id and DB().contacts[id]
    local looks = MessageLooksLFG(body)
    if not looks and type(existing) ~= "table" then
        return
    end
    local contact = EnsureContact(sender)
    if not contact then
        return
    end
    contact.listCleared = false
    AppendMessage(contact, body, incoming)
    if looks then
        contact.isLFG = true
        local act = InferActivity(body)
        if act then
            contact.activity = act
            contact.activities = contact.activities or { act }
        end
    end
    if incoming then
        contact.unread = (Fn.Num(contact.unread) or 0) + 1
    end
    if ns.Browse and ns.Browse.Refresh then
        ns.Browse.Refresh()
    end
end

function Whispers.RecordOutgoing(target, body, entry)
    local contact = EnsureContact(target)
    if not contact then
        return
    end
    contact.isLFG = true
    contact.listCleared = false
    AppendMessage(contact, body, false)
    if type(entry) == "table" then
        if entry.activity then
            contact.activity = Fn.Text(entry.activity)
        end
        if entry.level then
            contact.level = Fn.Num(entry.level)
        end
        if entry.class or entry.className then
            contact.class = Fn.Text(entry.className or entry.class)
        end
        if entry.roles then
            contact.roles = entry.roles
        end
        if entry.areaName then
            contact.areaName = Fn.Text(entry.areaName)
        end
    end
    if ns.Browse and ns.Browse.Refresh then
        ns.Browse.Refresh("whispers")
    end
end

local function StateReady()
    return type(_G.XiusLFGWhisperDB) == "table"
end

local function DrainEarly()
    if #earlyQueue == 0 then
        return
    end
    local queued = earlyQueue
    earlyQueue = {}
    for _, item in ipairs(queued) do
        SaveWhisper(item.name, item.body, item.incoming)
    end
end

local function OnChat(event, ...)
    if not enabled then
        return
    end
    local body, name
    if event == "CHAT_MSG_WHISPER" then
        body, name = ...
    elseif event == "CHAT_MSG_WHISPER_INFORM" then
        body, name = ...
    else
        return
    end
    body = Fn.Text(body)
    name = Fn.Text(name)
    if not body or not name then
        return
    end
    local incoming = event == "CHAT_MSG_WHISPER"
    if not StateReady() then
        insert(earlyQueue, { name = name, body = body, incoming = incoming })
        return
    end
    SaveWhisper(name, body, incoming)
end

function Whispers.GetMessages(id, includePending)
    local contacts = DB().contacts
    local c = contacts[id]
    if type(c) ~= "table" then
        return {}
    end
    local out = {}
    for _, msg in ipairs(c.messages or {}) do
        if type(msg) == "table" and Fn.Text(msg.body) then
            insert(out, msg)
        end
    end
    return out
end

function Whispers.GetUnreadCount()
    local total = 0
    for _, c in pairs(DB().contacts) do
        if type(c) == "table" and c.isLFG and not c.listCleared then
            total = total + (Fn.Num(c.unread) or 0)
        end
    end
    return total
end

function Whispers.MarkRead(id)
    local c = DB().contacts[id]
    if type(c) ~= "table" then
        return
    end
    c.unread = 0
    if ns.Browse and ns.Browse.Refresh then
        ns.Browse.Refresh()
    end
end

function Whispers.Delete(id)
    DB().contacts[id] = nil
    if ns.Browse and ns.Browse.Refresh then
        ns.Browse.Refresh()
    end
end

function Whispers.Clear()
    for id, c in pairs(DB().contacts) do
        if type(c) == "table" then
            c.listCleared = true
            c.unread = 0
        end
    end
    if ns.Browse and ns.Browse.Refresh then
        ns.Browse.Refresh()
    end
end

local function ContactToEntry(c, order)
    if type(c) ~= "table" or not c.isLFG or c.listCleared then
        return nil
    end
    local roles = c.roles
    if type(roles) ~= "table" then
        roles = {}
    end
    return {
        id = c.id,
        name = c.name,
        isWhisper = true,
        unread = Fn.Num(c.unread) or 0,
        leader = { name = c.name, class = c.class, level = c.level, areaName = c.areaName, roles = roles },
        class = c.class,
        level = c.level,
        roles = roles,
        areaName = c.areaName,
        activity = c.activity,
        activities = c.activities,
        comment = c.comment,
        groupListing = c.groupListing,
        listingComment = c.listingComment,
        playstyle = c.playstyle,
        playstyleID = c.playstyleID,
        newPlayerFriendly = c.newPlayerFriendly,
        isDelisted = c.isDelisted and true or false,
        order = order,
        conversationID = c.id,
    }
end

function Whispers.GetEntries()
    if not enabled then
        return {}
    end
    local list = {}
    local i = 0
    for _, c in pairs(DB().contacts) do
        local entry = ContactToEntry(c, i)
        if entry then
            i = i + 1
            insert(list, entry)
        end
    end
    sort(list, function(a, b)
        local ta = Fn.Num(a.order) or 0
        local tb = Fn.Num(b.order) or 0
        if ta ~= tb then
            return ta > tb
        end
        local na = Fn.Text(a.name) or ""
        local nb = Fn.Text(b.name) or ""
        return na < nb
    end)
    for idx, entry in ipairs(list) do
        entry.order = idx
    end
    return list
end

function Whispers.SyncListings(listings)
    -- Correlate open LFG contacts with live browse rows when possible.
    listings = Fn.Readable(listings, "table")
    if not listings then
        return
    end
    local byName = {}
    for _, entry in ipairs(listings) do
        local name = entry and Fn.Text(entry.name)
        if name then
            byName[lower(name)] = entry
        end
    end
    for _, c in pairs(DB().contacts) do
        if type(c) == "table" and Fn.Text(c.name) then
            local match = byName[lower(c.name)]
            if match then
                c.groupListing = match
                local note = ns.Filters and ns.Filters.GetListingNote and ns.Filters.GetListingNote(match)
                c.listingComment = note or match.comment
                c.isDelisted = match.isDelisted and true or false
            end
        end
    end
end

local listFrame
local selectedWhisperId

local WHISPER_ROW_H = 54
local WHISPER_HEADER_H = 30
local WHISPER_MIN_H = 155
local WHISPER_EMPTY_H = 44

local function EnsureListFrame()
    if listFrame then
        return listFrame
    end
    local Style = ns.Style
    local C = Style.COLORS
    Style.EnsureFonts()

    local f = Style.CreateSidePanel(_G.UIParent, "XiusLFGWhisperList")
    f:SetSize(440, 240)
    f:SetPoint("CENTER", 220, 0)
    f:SetFrameStrata("HIGH")
    f:Hide()
    f:SetMovable(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(self)
        local main = ns.Browse and ns.Browse.GetMainFrame and ns.Browse.GetMainFrame()
        if not main or not main:IsVisible() then
            self:StartMoving()
        end
    end)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)

    local header = CreateFrame("Frame", nil, f)
    header:SetPoint("TOPLEFT", 6, -5)
    header:SetPoint("TOPRIGHT", -6, -5)
    header:SetHeight(WHISPER_HEADER_H)
    f.header = header

    local hFill = header:CreateTexture(nil, "BACKGROUND")
    hFill:SetAllPoints()
    if Style.HasAtlas("common-button-list-collapseExpand") then
        hFill:SetAtlas("common-button-list-collapseExpand", false)
        hFill:SetVertexColor(unpack(C.paneHeaderTint))
    else
        Style.SetGradient(hFill, "VERTICAL", 0.16, 0.13, 0.095, 1, 0.22, 0.18, 0.13, 1)
    end

    local title = Style.Label(header, "Whispers (0)", "XiusLFGListingHeadingFont")
    title:SetPoint("LEFT", 8, 0)
    title:SetJustifyH("LEFT")
    title:SetWordWrap(false)
    f.title = title

    local close = Style.CreateCloseButton(header)
    close:SetSize(26, 26)
    close:SetPoint("RIGHT", header, "RIGHT", -2, 0)
    close:SetScript("OnClick", function()
        f:Hide()
        if ns.Browse and ns.Browse.SyncSidePanels then
            ns.Browse.SyncSidePanels()
        end
    end)

    local clear = Style.CreateBurgundyButton(header, "Clear All")
    clear:SetSize(66, 22)
    clear:SetPoint("RIGHT", close, "LEFT", -4, 0)
    clear:SetScript("OnClick", function()
        Whispers.Clear()
        Whispers.RefreshList()
    end)
    f.clearBtn = clear

    local scroll, child, slider = Style.CreateMinimalScroll(f, {
        width = 9,
        gap = 2,
        wheelStep = 48,
        pillThumb = true,
        leftRule = true,
    })
    scroll:SetPoint("TOPLEFT", header, "BOTTOMLEFT", 0, -2)
    scroll:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -16, 10)
    f.scroll = scroll
    f.child = child
    f.slider = slider
    f.rows = {}

    local empty = Style.Label(scroll, "No LFG whispers yet.", "XiusLFGTextFont")
    empty:SetPoint("TOP", scroll, "TOP", 0, -14)
    empty:SetTextColor(unpack(C.textMuted))
    f.emptyLabel = empty

    f:SetScript("OnSizeChanged", function()
        if f:IsShown() then
            Whispers.RefreshList()
        end
    end)

    listFrame = f
    return f
end

local function CreateWhisperRow(f, Style, C)
    local row = CreateFrame("Button", nil, f.child)
    row:SetHeight(WHISPER_ROW_H)
    row:RegisterForClicks("LeftButtonUp")

    local fill = row:CreateTexture(nil, "BACKGROUND")
    fill:SetPoint("TOPLEFT", 0, -2)
    fill:SetPoint("BOTTOMRIGHT", 0, 2)
    fill:SetColorTexture(C.rowTint[1], C.rowTint[2], C.rowTint[3], 0.036)
    row.fill = fill

    local hover = row:CreateTexture(nil, "HIGHLIGHT")
    hover:SetAllPoints(fill)
    hover:SetColorTexture(unpack(C.whisperHover))
    row.hover = hover

    local sel = CreateFrame("Frame", nil, row, "BackdropTemplate")
    Fn.GuardBackdrop(sel)
    sel:SetAllPoints(fill)
    sel:SetBackdrop({ edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
    sel:SetBackdropBorderColor(unpack(C.whisperSelectedBorder))
    sel:Hide()
    row.selection = sel

    local rule = row:CreateTexture(nil, "BACKGROUND", nil, 2)
    rule:SetPoint("BOTTOMLEFT", 0, 0)
    rule:SetPoint("BOTTOMRIGHT", 0, 0)
    rule:SetHeight(1)
    rule:SetColorTexture(unpack(C.whisperRule))

    row.unreadGradient = row:CreateTexture(nil, "BACKGROUND", nil, 1)
    row.unreadGradient:SetPoint("TOPLEFT", fill, "TOPLEFT")
    row.unreadGradient:SetPoint("BOTTOMLEFT", fill, "BOTTOMLEFT")
    row.unreadGradient:SetWidth(84)
    Style.SetGradient(row.unreadGradient, "HORIZONTAL", 1, 0.74, 0.28, 0.15, 1, 0.74, 0.28, 0)
    row.unreadGradient:Hide()

    row.unreadGlow = row:CreateTexture(nil, "BACKGROUND", nil, 2)
    row.unreadGlow:SetPoint("TOPLEFT", fill, "TOPLEFT", 2, 0)
    row.unreadGlow:SetPoint("BOTTOMLEFT", fill, "BOTTOMLEFT", 2, 0)
    row.unreadGlow:SetWidth(16)
    Style.SetGradient(row.unreadGlow, "HORIZONTAL", 1, 0.74, 0.28, 0.50, 1, 0.74, 0.28, 0)
    row.unreadGlow:Hide()

    row.unreadBar = row:CreateTexture(nil, "ARTWORK")
    row.unreadBar:SetPoint("TOPLEFT", row.unreadGlow, "TOPLEFT")
    row.unreadBar:SetPoint("BOTTOMLEFT", row.unreadGlow, "BOTTOMLEFT")
    row.unreadBar:SetWidth(3)
    row.unreadBar:SetColorTexture(1, 0.87, 0.46, 1)
    row.unreadBar:Hide()

    row.name = Style.Label(row, "", "XiusLFGHeadingFont")
    row.name:SetPoint("TOPLEFT", 10, -7)
    row.name:SetHeight(18)
    row.name:SetJustifyH("LEFT")
    row.name:SetWordWrap(false)
    row.name:SetMaxLines(1)

    row.meta = Style.Label(row, "", "XiusLFGListingActivityFont")
    row.meta:SetPoint("LEFT", row.name, "RIGHT", 8, 0)
    row.meta:SetPoint("RIGHT", row, "RIGHT", -32, 0)
    row.meta:SetHeight(16)
    row.meta:SetJustifyH("LEFT")
    row.meta:SetWordWrap(false)
    row.meta:SetMaxLines(1)
    row.meta:SetTextColor(0.75, 0.70, 0.63)

    row.snippet = Style.Label(row, "", "XiusLFGTextFont")
    row.snippet:SetPoint("TOPLEFT", 10, -28)
    row.snippet:SetPoint("RIGHT", row, "RIGHT", -32, 0)
    row.snippet:SetHeight(18)
    row.snippet:SetJustifyH("LEFT")
    row.snippet:SetWordWrap(false)
    row.snippet:SetMaxLines(1)

    local del = CreateFrame("Button", nil, row)
    del:SetSize(20, 20)
    del:SetPoint("RIGHT", -6, 0)
    del:RegisterForClicks("LeftButtonUp")
    local delX = CreateFrame("Frame", nil, del)
    delX:SetSize(10, 10)
    delX:SetPoint("CENTER")
    delX:EnableMouse(false)
    for _, pts in ipairs({ { -3.5, 3.5, 3.5, -3.5 }, { -3.5, -3.5, 3.5, 3.5 } }) do
        local line = delX:CreateLine(nil, "ARTWORK")
        line:SetThickness(1.5)
        line:SetColorTexture(0.82, 0.42, 0.32, 0.9)
        line:SetStartPoint("CENTER", delX, pts[1], pts[2])
        line:SetEndPoint("CENTER", delX, pts[3], pts[4])
    end
    Style.AddContactFeedback(del, delX, 18 / 23)
    del:SetScript("OnClick", function()
        if row.entry and row.entry.id then
            Whispers.Delete(row.entry.id)
            Whispers.RefreshList()
        end
    end)
    row.deleteBtn = del

    row:SetScript("OnClick", function(self)
        local ent = self.entry
        if not ent then
            return
        end
        selectedWhisperId = ent.id
        Whispers.MarkRead(ent.id)
        if ns.Details and ns.Details.Show then
            ns.Details.Show(ent)
        end
        Whispers.RefreshList()
    end)

    return row
end

function Whispers.GetFrame()
    return listFrame
end

function Whispers.GetFittedHeight(maxHeight)
    local entries = Whispers.GetEntries()
    local headerSpace = WHISPER_HEADER_H + 17
    if #entries == 0 then
        return math.min(maxHeight or 240, math.max(WHISPER_MIN_H, headerSpace + WHISPER_EMPTY_H))
    end
    local wanted = headerSpace + #entries * WHISPER_ROW_H
    return math.min(maxHeight or 306, math.max(WHISPER_MIN_H, wanted))
end

function Whispers.SetSelected(id)
    selectedWhisperId = id
    if listFrame and listFrame:IsShown() then
        Whispers.RefreshList()
    end
end

function Whispers.RefreshList()
    local f = EnsureListFrame()
    local Style = ns.Style
    local C = Style.COLORS
    local entries = Whispers.GetEntries()

    local width = math.max(200, (f.scroll:GetWidth() or (f:GetWidth() - 28)))
    f.child:SetWidth(width)

    local y = 0
    for i, entry in ipairs(entries) do
        local row = f.rows[i]
        if not row then
            row = CreateWhisperRow(f, Style, C)
            f.rows[i] = row
        end
        row.entry = entry
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", f.child, "TOPLEFT", 0, -y)
        row:SetPoint("TOPRIGHT", f.child, "TOPRIGHT", 0, -y)

        local unread = (entry.unread or 0) > 0
        row.unreadGradient:SetShown(unread)
        row.unreadGlow:SetShown(unread)
        row.unreadBar:SetShown(unread)

        local isSel = selectedWhisperId ~= nil and selectedWhisperId == entry.id
        row.selection:SetShown(isSel)
        row.hover:SetShown(not isSel)

        row.name:SetText(entry.name or "?")
        row.name:SetTextColor(Style.ClassColorRGB(entry.class))
        local nameW = math.min(math.floor(width * 0.42), math.ceil(row.name:GetUnboundedStringWidth() or 80))
        row.name:SetWidth(math.max(24, nameW))

        local metaParts = {}
        if entry.level then
            metaParts[#metaParts + 1] = tostring(entry.level)
        end
        if entry.activity then
            metaParts[#metaParts + 1] = entry.activity
        end
        row.meta:SetText(table.concat(metaParts, " · "))

        row.snippet:SetText(entry.comment or "")
        if unread then
            row.snippet:SetTextColor(1, 0.94, 0.66)
        else
            row.snippet:SetTextColor(0.96, 0.85, 0.56)
        end

        row:Show()
        y = y + WHISPER_ROW_H
    end
    for i = #entries + 1, #f.rows do
        f.rows[i]:Hide()
    end

    f.emptyLabel:SetShown(#entries == 0)
    f.clearBtn:SetEnabled(#entries > 0)
    f.scroll:UpdateRange(math.max(20, y), false)

    local unread = Whispers.GetUnreadCount()
    if unread > 0 then
        f.title:SetText(format("Whispers (%d)  ·  %d unread", #entries, unread))
    else
        f.title:SetText(format("Whispers (%d)", #entries))
    end
end

function Whispers.RefreshListIfShown()
    if listFrame and listFrame:IsShown() then
        Whispers.RefreshList()
    end
end

function Whispers.Toggle()
    if not enabled then
        return
    end
    local f = EnsureListFrame()
    if f:IsShown() then
        f:Hide()
    else
        Whispers.RefreshList()
        f:Show()
    end
    if ns.Browse and ns.Browse.SyncSidePanels then
        ns.Browse.SyncSidePanels()
    end
end

function Whispers.ApplySettings()
    enabled = Fn.IsFeatureEnabled("whisperList")
    if frame then
        if enabled then
            frame:RegisterEvent("CHAT_MSG_WHISPER")
            frame:RegisterEvent("CHAT_MSG_WHISPER_INFORM")
        else
            frame:UnregisterEvent("CHAT_MSG_WHISPER")
            frame:UnregisterEvent("CHAT_MSG_WHISPER_INFORM")
            if listFrame then
                listFrame:Hide()
            end
        end
    end
end

function Whispers.OnLoaded()
    DB()
    DrainEarly()
    if not frame then
        frame = CreateFrame("Frame")
        frame:SetScript("OnEvent", function(_, event, ...)
            OnChat(event, ...)
        end)
    end
    Whispers.ApplySettings()
end