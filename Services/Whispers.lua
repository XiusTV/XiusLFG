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
local knownListingNames = {}
local abs = math.abs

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

local function StripRealmKey(name)
    local n = NormalizeName(name)
    if not n then
        return nil
    end
    local short = gsub(n, "%-.*$", "")
    if short == "" then
        return nil
    end
    return "whisper:" .. lower(short)
end

function Whispers.ContactId(name)
    return ContactId(name)
end

local function FindContact(idOrName, fallbackName)
    local contacts = DB().contacts
    if type(idOrName) == "string" and type(contacts[idOrName]) == "table" then
        return contacts[idOrName]
    end
    if type(idOrName) == "string" then
        local cid = ContactId(idOrName)
        if cid and type(contacts[cid]) == "table" then
            return contacts[cid]
        end
        local sk = StripRealmKey(idOrName)
        if sk and type(contacts[sk]) == "table" then
            return contacts[sk]
        end
    end
    if type(fallbackName) == "string" then
        local fid = ContactId(fallbackName)
        if fid and type(contacts[fid]) == "table" then
            return contacts[fid]
        end
        local fsk = StripRealmKey(fallbackName)
        if fsk and type(contacts[fsk]) == "table" then
            return contacts[fsk]
        end
    end
    return nil
end

local function IsKnownListingSender(sender)
    local n = NormalizeName(sender)
    if not n then
        return false
    end
    local low = lower(n)
    local shortLow = lower(gsub(n, "%-.*$", ""))
    return knownListingNames[low] == true or knownListingNames[shortLow] == true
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
        local count, oldestId, oldestOrder = 0, nil, nil
        for k, v in pairs(contacts) do
            count = count + 1
            local ord = (type(v) == "table" and tonumber(v.order)) or 0
            if oldestOrder == nil or ord < oldestOrder then
                oldestOrder = ord
                oldestId = k
            end
        end
        if count >= 150 and oldestId ~= nil then
            contacts[oldestId] = nil
        end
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
        return false
    end
    contact.messages = contact.messages or {}
    local isIn = incoming and true or false
    local now = time()
    local last = contact.messages[#contact.messages]
    if last and last.incoming == isIn and last.body == body and abs(now - (Fn.Num(last.time) or 0)) <= 3 then
        return false
    end
    insert(contact.messages, {
        body = body,
        incoming = isIn,
        time = now,
    })
    while #contact.messages > 40 do
        table.remove(contact.messages, 1)
    end
    contact.comment = body
    contact.order = now
    contact.incoming = isIn
    return true
end

local function SaveWhisper(sender, body, incoming)
    if incoming and ns.GuildIgnore and ns.GuildIgnore.HandleWhisper then
        if ns.GuildIgnore.HandleWhisper(sender, body) then
            return
        end
    end
    local existing = FindContact(sender)
    local looks = MessageLooksLFG(body)
    local isListed = IsKnownListingSender(sender)
    local isViewing = ns.Details and ns.Details.IsViewingName and ns.Details.IsViewingName(sender)
    if not looks and type(existing) ~= "table" and not isListed and not isViewing then
        return
    end
    local contact = existing or EnsureContact(sender)
    if not contact then
        return
    end
    contact.listCleared = false
    if not AppendMessage(contact, body, incoming) then
        return
    end
    contact.isLFG = true
    if looks then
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
    Whispers.RefreshListIfShown()
    if ns.Details and ns.Details.OnWhisperUpdated then
        ns.Details.OnWhisperUpdated(contact.id, contact.name)
    end
end

function Whispers.RecordOutgoing(target, body, entry)
    local contact = FindContact(target) or EnsureContact(target)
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
    Whispers.RefreshListIfShown()
    if ns.Details and ns.Details.OnWhisperUpdated then
        ns.Details.OnWhisperUpdated(contact.id, contact.name)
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

function Whispers.GetMessages(id, nameFallback)
    local c = FindContact(id, nameFallback)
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

function Whispers.MarkRead(id, nameFallback)
    local c = FindContact(id, nameFallback)
    if type(c) ~= "table" then
        return
    end
    if (Fn.Num(c.unread) or 0) == 0 then
        return
    end
    c.unread = 0
    if ns.Browse and ns.Browse.Refresh then
        ns.Browse.Refresh()
    end
    Whispers.RefreshListIfShown()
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
        order = Fn.Num(c.order) or order,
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
    for k in pairs(knownListingNames) do
        knownListingNames[k] = nil
    end
    local byName = {}
    for _, entry in ipairs(listings) do
        local name = entry and (Fn.Text(entry.name) or (entry.leader and Fn.Text(entry.leader.name)))
        if name then
            local norm = NormalizeName(name) or name
            local low = lower(norm)
            local shortLow = lower(gsub(norm, "%-.*$", ""))
            knownListingNames[low] = true
            knownListingNames[shortLow] = true
            byName[low] = entry
            byName[shortLow] = entry
        end
    end
    for _, c in pairs(DB().contacts) do
        if type(c) == "table" and Fn.Text(c.name) then
            local norm = NormalizeName(c.name) or c.name
            local match = byName[lower(norm)] or byName[lower(gsub(norm, "%-.*$", ""))]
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

function Whispers.OnChatEvent(event, ...)
    OnChat(event, ...)
end

function Whispers.ApplySettings()
    if ns.GuildIgnore and ns.GuildIgnore.SyncListeners then
        ns.GuildIgnore.SyncListeners()
    end
    enabled = Fn.IsFeatureEnabled("whisperList")
    if not enabled and listFrame then
        listFrame:Hide()
    end
    -- Deduplicated through Modules/Chat/Core.lua's single chat-event listener.
    if ns.Chat and ns.Chat.Fn and ns.Chat.Fn.ApplyEnabled then
        ns.Chat.Fn.ApplyEnabled()
    end
end

function Whispers.OnLoaded()
    DB()
    DrainEarly()
    Whispers.ApplySettings()
end

---------------------------------------------------------------------------
-- Guild blacklist, passive guild cache, and invite-request auto-reply
---------------------------------------------------------------------------

local GuildIgnore = ns.GuildIgnore or {}
ns.GuildIgnore = GuildIgnore

local Const = ns.Const
local next = next
local gmatch = string.gmatch

local REPLY_COOLDOWN = 60
local MAX_CACHED_PLAYERS = 2000

local INVITE_REQUEST_PATTERNS = {
    "^inv$",
    "^inv[%s%p]",
    "invite me",
    "inv me",
    "can i join",
    "may i join",
    "group up",
    "any room",
    "got room",
    "spot for",
    "take me",
    "need a?n? ?inv",
    "please inv",
    "pls inv",
    "plz inv",
}

local playerGuilds = {}
local playerGuildCount = 0
local lastReplyAt = {}
local guildEventFrame

local function TrimGuild(s)
    s = gsub(s, "^%s+", "")
    s = gsub(s, "%s+$", "")
    return s
end

local function NormalizeGuild(raw)
    local s = Fn.Text(raw)
    if not s then
        return nil, nil
    end
    s = TrimGuild(s)
    s = gsub(s, "^<+", "")
    s = gsub(s, ">+$", "")
    s = TrimGuild(s)
    if s == "" then
        return nil, nil
    end
    return lower(s), s
end

local function GuildStore()
    local opts = Fn.OptionsDB()
    if type(opts.ignoredGuilds) ~= "table" then
        opts.ignoredGuilds = {}
    end
    return opts.ignoredGuilds
end

function GuildIgnore.SyncListeners()
    if not guildEventFrame then
        return
    end
    local store = GuildStore()
    local want = store and type(store) == "table" and next(store) ~= nil
    if want then
        guildEventFrame:RegisterEvent("WHO_LIST_UPDATE")
        guildEventFrame:RegisterEvent("PLAYER_TARGET_CHANGED")
        guildEventFrame:RegisterEvent("UPDATE_MOUSEOVER_UNIT")
        if not guildEventFrame._rosterCallback then
            guildEventFrame:RegisterEvent("GROUP_ROSTER_UPDATE")
        end
        return
    end
    guildEventFrame:UnregisterEvent("WHO_LIST_UPDATE")
    guildEventFrame:UnregisterEvent("PLAYER_TARGET_CHANGED")
    guildEventFrame:UnregisterEvent("UPDATE_MOUSEOVER_UNIT")
    guildEventFrame:UnregisterEvent("GROUP_ROSTER_UPDATE")
end

local function NormalizeGuildEntry(key, raw)
    if type(raw) == "table" then
        local normKey, display = NormalizeGuild(raw.name or key)
        if not normKey then
            return nil
        end
        local reason = Fn.Text(raw.reason)
        reason = reason and TrimGuild(reason) or ""
        return { key = normKey, name = display, reason = reason }
    elseif type(raw) == "string" then
        local normKey, display = NormalizeGuild(key)
        if not normKey then
            return nil
        end
        return { key = normKey, name = display, reason = TrimGuild(raw) }
    end
    return nil
end

function GuildIgnore.HasAny()
    return next(GuildStore()) ~= nil
end

function GuildIgnore.Get(nameOrKey)
    local key = NormalizeGuild(nameOrKey)
    if not key then
        return nil
    end
    local store = GuildStore()
    local raw = store[key]
    if raw == nil then
        return nil
    end
    return NormalizeGuildEntry(key, raw)
end

function GuildIgnore.List()
    local out = {}
    for key, raw in pairs(GuildStore()) do
        local rec = NormalizeGuildEntry(key, raw)
        if rec then
            insert(out, rec)
        end
    end
    sort(out, function(a, b)
        return a.key < b.key
    end)
    return out
end

function GuildIgnore.Add(guildName, reason)
    local key, display = NormalizeGuild(guildName)
    if not key then
        return false, "Enter a valid guild name."
    end
    local cleanReason = Fn.Text(reason)
    cleanReason = cleanReason and TrimGuild(cleanReason) or ""
    local store = GuildStore()
    store[key] = {
        name = display,
        reason = cleanReason,
    }
    if Fn.ApplyLive then
        Fn.ApplyLive()
    end
    return true, display
end

function GuildIgnore.Remove(nameOrKey)
    local key = NormalizeGuild(nameOrKey)
    if not key then
        return false
    end
    local store = GuildStore()
    if store[key] == nil then
        return false
    end
    store[key] = nil
    if Fn.ApplyLive then
        Fn.ApplyLive()
    end
    return true
end

local function GuildPlayerKeys(name)
    local n = NormalizeName(name)
    if not n then
        return nil, nil
    end
    local low = lower(n)
    local shortLow = lower(gsub(n, "%-.*$", ""))
    return low, shortLow
end

function GuildIgnore.CachePlayerGuild(playerName, guildName)
    local low, shortLow = GuildPlayerKeys(playerName)
    local _, guild = NormalizeGuild(guildName)
    if not low or not guild then
        return
    end
    if playerGuildCount >= MAX_CACHED_PLAYERS and not playerGuilds[low] then
        playerGuilds = {}
        playerGuildCount = 0
    end
    if not playerGuilds[low] then
        playerGuildCount = playerGuildCount + 1
    end
    playerGuilds[low] = guild
    if shortLow and shortLow ~= low then
        playerGuilds[shortLow] = guild
    end
end

function GuildIgnore.GetPlayerGuild(playerName)
    local low, shortLow = GuildPlayerKeys(playerName)
    if not low then
        return nil
    end
    return playerGuilds[low] or (shortLow and playerGuilds[shortLow]) or nil
end

local function CacheUnitGuild(unit)
    if type(_G.UnitIsPlayer) ~= "function" or type(_G.UnitName) ~= "function" or type(_G.GetGuildInfo) ~= "function" then
        return
    end
    local isPlayer = Fn.Readable(Fn.SafeCall(_G.UnitIsPlayer, unit), "boolean")
    if isPlayer ~= true then
        return
    end
    local name, realm = Fn.SafeCall(_G.UnitName, unit)
    name = Fn.Text(name)
    if not name then
        return
    end
    realm = Fn.Text(realm)
    if realm then
        name = name .. "-" .. realm
    end
    local guildName = Fn.Text(Fn.SafeCall(_G.GetGuildInfo, unit))
    if guildName then
        GuildIgnore.CachePlayerGuild(name, guildName)
    end
end

local function CacheWhoResults()
    local fl = _G.C_FriendList
    if type(fl) ~= "table" or type(fl.GetNumWhoResults) ~= "function" or type(fl.GetWhoInfo) ~= "function" then
        return
    end
    local count = Fn.Num(Fn.SafeCall(fl.GetNumWhoResults))
    if not count or count <= 0 then
        return
    end
    for i = 1, count do
        local info = Fn.Readable(Fn.SafeCall(fl.GetWhoInfo, i), "table")
        if info then
            local fullName = Fn.Text(info.fullName)
            local guildName = Fn.Text(info.fullGuildName)
            if fullName and guildName then
                GuildIgnore.CachePlayerGuild(fullName, guildName)
            end
        end
    end
end

local function CacheGroupRoster()
    for i = 1, 4 do
        CacheUnitGuild("party" .. i)
    end
    for i = 1, 40 do
        CacheUnitGuild("raid" .. i)
    end
end

function GuildIgnore.MatchText(text)
    if not GuildIgnore.HasAny() then
        return nil
    end
    text = Fn.Text(text)
    if not text then
        return nil
    end
    for tag in gmatch(text, "<([^<>]+)>") do
        local rec = GuildIgnore.Get(tag)
        if rec then
            return rec
        end
    end
    return nil
end

function GuildIgnore.MatchPlayer(playerName, text)
    if not GuildIgnore.HasAny() then
        return nil
    end
    local guild = GuildIgnore.GetPlayerGuild(playerName)
    if guild then
        local rec = GuildIgnore.Get(guild)
        if rec then
            return rec
        end
    end
    return GuildIgnore.MatchText(text)
end

function GuildIgnore.MatchListing(entry)
    if not GuildIgnore.HasAny() or type(entry) ~= "table" or entry.hasSelf then
        return nil
    end
    local rec = GuildIgnore.Get(entry.guildName)
    if rec then
        return rec
    end
    if type(entry.leader) == "table" then
        rec = GuildIgnore.Get(entry.leader.guildName) or GuildIgnore.MatchPlayer(entry.leader.name)
        if rec then
            return rec
        end
    end
    rec = GuildIgnore.MatchPlayer(entry.name)
    if rec then
        return rec
    end
    if type(entry.members) == "table" then
        for i = 1, #entry.members do
            local m = entry.members[i]
            if type(m) == "table" then
                rec = GuildIgnore.Get(m.guildName) or GuildIgnore.MatchPlayer(m.name)
                if rec then
                    return rec
                end
            end
        end
    end
    return GuildIgnore.MatchText(entry.title) or GuildIgnore.MatchText(entry.comment)
end

function GuildIgnore.IsInviteRequest(text)
    text = lower(Fn.Text(text) or "")
    if text == "" then
        return false
    end
    local padded = " " .. text .. " "
    if find(padded, "[^%a]inv[^%a]") or find(padded, "[^%a]invite[^%a]") then
        return true
    end
    for i = 1, #INVITE_REQUEST_PATTERNS do
        if find(text, INVITE_REQUEST_PATTERNS[i]) then
            return true
        end
    end
    return false
end

function GuildIgnore.BuildReply(record)
    if type(record) ~= "table" then
        return nil
    end
    local opts = Fn.OptionsDB()
    local tpl = Fn.Text(opts.blacklistTemplate) or Const.DEFAULT_BLACKLIST_WHISPER
    local guild = Fn.Text(record.name) or "your guild"
    local reason = Fn.Text(record.reason) or Const.DEFAULT_BLACKLIST_REASON
    local out = gsub(tpl, "%[guild%]", function()
        return guild
    end)
    out = gsub(out, "%[reason%]", function()
        return reason
    end)
    return out
end

function GuildIgnore.HandleWhisper(sender, body)
    if not GuildIgnore.HasAny() then
        return nil
    end
    local rec = GuildIgnore.MatchPlayer(sender, body)
    if not rec then
        return nil
    end
    if Fn.IsFeatureEnabled("guildIgnoreReply") and GuildIgnore.IsInviteRequest(body) then
        local key = GuildPlayerKeys(sender)
        local now = time()
        if key and (not lastReplyAt[key] or (now - lastReplyAt[key]) >= REPLY_COOLDOWN) then
            local reply = GuildIgnore.BuildReply(rec)
            if reply and ns.Requests and type(ns.Requests.SendWhisper) == "function" then
                if ns.Requests.SendWhisper(sender, reply) then
                    local rc = 0
                    for k, t in pairs(lastReplyAt) do
                        if (now - t) >= REPLY_COOLDOWN then
                            lastReplyAt[k] = nil
                        else
                            rc = rc + 1
                        end
                    end
                    if rc >= 128 then
                        wipe(lastReplyAt)
                    end
                    lastReplyAt[key] = now
                    Fn.Print(format("Auto-replied to %s <%s>.", NormalizeName(sender) or sender, rec.name))
                end
            end
        end
    end
    return rec
end

function GuildIgnore.OnLoaded()
    GuildStore()
    if not guildEventFrame then
        guildEventFrame = CreateFrame("Frame")
        local core = _G.XiusCore or _G.XiusUI
        if type(core) == "table" and type(core.RegisterCallback) == "function" then
            guildEventFrame._rosterCallback = true
            core:RegisterCallback("XIUS_ROSTER_UPDATED", guildEventFrame, function()
                local store = GuildStore()
                if store and type(store.guilds) == "table" and next(store.guilds) ~= nil then
                    CacheGroupRoster()
                end
            end)
        else
            guildEventFrame:RegisterEvent("GROUP_ROSTER_UPDATE")
        end
        guildEventFrame:SetScript("OnEvent", function(_, event)
            local store = GuildStore()
            if not (store and type(store.guilds) == "table" and next(store.guilds) ~= nil) then
                return
            end
            if event == "WHO_LIST_UPDATE" then
                CacheWhoResults()
            elseif event == "PLAYER_TARGET_CHANGED" then
                CacheUnitGuild("target")
            elseif event == "UPDATE_MOUSEOVER_UNIT" then
                CacheUnitGuild("mouseover")
            elseif event == "GROUP_ROSTER_UPDATE" then
                CacheGroupRoster()
            end
        end)
    end
    GuildIgnore.SyncListeners()
end