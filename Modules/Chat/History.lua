--[[
    Xius Chat — History
    Per-thread message store, drafts, unread badges, pins, and mutes.
]]

local addonName, rootNS = ...
rootNS.Chat = rootNS.Chat or {}
local ns = rootNS.Chat

local History = ns.History
local Fn = ns.Fn

local type = type
local pairs = pairs
local time = time
local date = date
local lower = string.lower
local gsub = string.gsub
local format = string.format
local remove = table.remove
local sort = table.sort

local function Store()
    local store = Fn.Store()
    store.threads = store.threads or {}
    store.drafts = store.drafts or {}
    store.pins = store.pins or {}
    store.mutes = store.mutes or {}
    store.unread = store.unread or {}
    return store
end

local function TrimThread(thread)
    local limit = Fn.HistoryLimit()
    local messages = thread.messages
    if type(messages) ~= "table" then
        thread.messages = {}
        return
    end
    while #messages > limit do
        remove(messages, 1)
    end
end

function History.OnLoaded()
    Store()
end

function History.GetThread(id)
    if type(id) ~= "string" then
        return nil
    end
    return Store().threads[id]
end

function History.EnsureThread(id, info)
    local store = Store()
    local thread = store.threads[id]
    if type(thread) ~= "table" then
        thread = {
            id = id,
            messages = {},
        }
        store.threads[id] = thread
    end
    if type(info) == "table" then
        for key, value in pairs(info) do
            if value ~= nil then
                thread[key] = value
            end
        end
    end
    thread.id = id
    thread.messages = thread.messages or {}
    return thread
end

function History.AddMessage(id, info, msg)
    local thread = History.EnsureThread(id, info)
    local entry = {
        t = msg.t or time(),
        from = msg.from or "Unknown",
        text = msg.text or "",
        outgoing = msg.outgoing and true or false,
        class = msg.class,
        guid = msg.guid,
    }
    thread.messages[#thread.messages + 1] = entry
    thread.last = entry.t
    thread.preview = entry.text
    thread.lastFrom = entry.from
    TrimThread(thread)
    return thread, entry
end

function History.SetDraft(id, text)
    if type(id) ~= "string" then
        return
    end
    local store = Store()
    if type(text) == "string" and text ~= "" then
        store.drafts[id] = text
    else
        store.drafts[id] = nil
    end
end

function History.GetDraft(id)
    if type(id) ~= "string" then
        return ""
    end
    return Store().drafts[id] or ""
end

function History.IsPinned(id)
    return Store().pins[id] and true or false
end

function History.TogglePin(id)
    local store = Store()
    store.pins[id] = not store.pins[id] or nil
    return store.pins[id] and true or false
end

function History.IsMuted(id)
    return Store().mutes[id] and true or false
end

function History.ToggleMute(id)
    local store = Store()
    store.mutes[id] = not store.mutes[id] or nil
    return store.mutes[id] and true or false
end

function History.Unread(id)
    return Store().unread[id] or 0
end

function History.AddUnread(id, urgent)
    local store = Store()
    if History.IsMuted(id) then
        return
    end
    local n = (store.unread[id] or 0) + 1
    store.unread[id] = n
    if urgent then
        store.unread[id .. ":urgent"] = (store.unread[id .. ":urgent"] or 0) + 1
    end
end

function History.ClearThread(id)
    local thread = History.GetThread(id)
    if not thread then
        return
    end
    thread.messages = {}
    thread.preview = ""
    thread.lastFrom = nil
end

function History.ClearUnread(id)
    local store = Store()
    store.unread[id] = nil
    store.unread[id .. ":urgent"] = nil
end

function History.UrgentUnread(id)
    return Store().unread[id .. ":urgent"] or 0
end

function History.TotalUnread()
    return History.TabUnread("whispers") + History.TabUnread("groups") + History.TabUnread("channels")
end

function History.MarkAllRead()
    local store = Store()
    store.unread = {}
end

function History.TabUnread(tab)
    local store = Store()
    local total = 0
    for id, thread in pairs(store.threads) do
        if type(thread) == "table" and thread.tab == tab then
            local n = store.unread[id] or 0
            if thread.busy then
                n = store.unread[id .. ":urgent"] or 0
            end
            total = total + n
        end
    end
    return total
end

function History.SortedThreads(tab, query)
    local store = Store()
    local list = {}
    query = type(query) == "string" and lower(query) or ""
    for id, thread in pairs(store.threads) do
        if type(thread) == "table" and thread.tab == tab then
            local show = true
            if thread.tab == "channels" and ns.Channels.IsWatched and not ns.Channels.IsWatched(thread.channelKey) then
                show = false
            end
            if show and query ~= "" then
                local name = lower(thread.name or "")
                local preview = lower(thread.preview or "")
                if not name:find(query, 1, true) and not preview:find(query, 1, true) then
                    show = false
                end
            end
            if show then
                list[#list + 1] = thread
            end
        end
    end
    sort(list, function(a, b)
        local ap = History.IsPinned(a.id) and 1 or 0
        local bp = History.IsPinned(b.id) and 1 or 0
        if ap ~= bp then
            return ap > bp
        end
        return (a.last or 0) > (b.last or 0)
    end)
    return list
end

function History.BuildLines(thread)
    local lines = {}
    if type(thread) ~= "table" or type(thread.messages) ~= "table" then
        return lines
    end
    local lastDay
    local showTime = Fn.Settings().showTimestamps ~= false
    for i = 1, #thread.messages do
        local msg = thread.messages[i]
        local stamp = msg.t or time()
        local day = date("%Y-%m-%d", stamp)
        if day ~= lastDay then
            lines[#lines + 1] = {
                kind = "date",
                text = date("%A, %B %d", stamp),
            }
            lastDay = day
        end
        local prefix = ""
        if showTime then
            prefix = "|cff808080" .. date("%H:%M", stamp) .. "|r "
        end
        local r, g, b = Fn.ClassColor(msg.class)
        local hex = format("%02x%02x%02x", (r or 1) * 255, (g or 1) * 255, (b or 1) * 255)
        local name = msg.from or "Unknown"
        if msg.outgoing then
            name = Fn.PlayerName() or "You"
        end
        local suffix = msg.failed and " |cffff5555[Offline / Not Found]|r" or ""
        lines[#lines + 1] = {
            kind = "msg",
            index = i,
            text = prefix .. "|cff" .. hex .. name .. "|r: " .. (msg.text or "") .. suffix,
            raw = msg.text or "",
            from = name,
            outgoing = msg.outgoing,
            failed = msg.failed,
            class = msg.class,
            stamp = stamp,
            stampText = showTime and date("%H:%M", stamp) or "",
            body = (msg.text or "") .. suffix,
            nameHex = hex,
        }
    end
    return lines
end

local function WhisperId(name, bn)
    if bn then
        return "bn:" .. tostring(bn)
    end
    if type(name) ~= "string" then
        return nil
    end
    local short = Fn.ShortName(name)
    if not short then
        return nil
    end
    return "whisper:" .. lower(short)
end

local function ChannelKeyFromEvent(channelString, channelBaseName)
    local base = Fn.Text(channelBaseName) or Fn.Text(channelString)
    if not base then
        return nil
    end
    base = gsub(base, "^%d+%.%s*", "")
    base = gsub(base, "%s*%-.*$", "")
    return ns.Channels.NormalizeKey(base)
end

local lockdownLines = {}
local replayedLineIDs = {}

function History.MarkLastOutgoingFailed(playerName)
    local id = WhisperId(playerName, nil)
    if not id then
        return false
    end
    local thread = History.GetThread(id)
    if not (thread and type(thread.messages) == "table") then
        return false
    end
    local now = time()
    for i = #thread.messages, 1, -1 do
        local m = thread.messages[i]
        if m and m.outgoing and not m.failed and (now - (m.t or 0)) <= 15 then
            m.failed = true
            Fn.ScheduleRefresh()
            return true
        end
    end
    return false
end

function History.ReplayLockdownLines()
    if #lockdownLines == 0 or Fn.ChatLocked() then
        return
    end
    local ci = _G.C_ChatInfo
    if not (ci and ci.GetChatLineText and ci.GetChatLineSenderName) then
        lockdownLines = {}
        return
    end
    local pending = lockdownLines
    lockdownLines = {}
    local stillLocked = {}
    local replayed = 0
    for i = 1, #pending do
        local entry = pending[i]
        local lid = entry.lineID
        if lid and not replayedLineIDs[lid] then
            local valid = true
            if ci.IsValidChatLine then
                local okV, v = pcall(ci.IsValidChatLine, lid)
                valid = okV and not Fn.Hidden(v) and v and true or false
            end
            if valid then
                local txt = Fn.SafeCall(ci.GetChatLineText, lid)
                local snd = Fn.SafeCall(ci.GetChatLineSenderName, lid)
                local g = ci.GetChatLineSenderGUID and Fn.SafeCall(ci.GetChatLineSenderGUID, lid) or nil
                if txt and snd then
                    replayedLineIDs[lid] = true
                    replayed = replayed + 1
                    History.Ingest(entry.event, txt, snd, nil, nil, nil, nil, nil, nil, nil, nil, lid, g)
                else
                    stillLocked[#stillLocked + 1] = entry
                end
            end
        end
    end
    if #stillLocked > 0 then
        lockdownLines = stillLocked
        if _G.C_Timer and _G.C_Timer.After then
            _G.C_Timer.After(0.5, History.ReplayLockdownLines)
        end
    elseif replayed > 0 then
        Fn.Print("Replayed " .. tostring(replayed) .. " whisper(s) received during combat lockdown.")
    end
end

function History.Ingest(event, ...)
    local rawText = select(1, ...)
    local text = Fn.Text(rawText)
    local sender = Fn.NormalizeName(select(2, ...))
    local lineID = Fn.Num(select(11, ...))
    local guid = Fn.Text(select(12, ...))
    local bnSender = Fn.Num(select(13, ...))
    if not text then
        -- Capture whisper lineID during combat/chat secret lockdown for post-combat replay
        if (event == "CHAT_MSG_WHISPER" or event == "CHAT_MSG_WHISPER_INFORM")
            and lineID and not replayedLineIDs[lineID] and #lockdownLines < 80 then
            lockdownLines[#lockdownLines + 1] = {
                event = event,
                lineID = lineID,
                ts = time(),
            }
        end
        return
    end
    if Fn.IsSpam(sender or "Unknown", text) then
        return
    end

    local outgoing = false
    local tab, kind, id, info
    local chatType, target, channelKey, channelIndex
    local busy = false

    if event == "CHAT_MSG_WHISPER" or event == "CHAT_MSG_WHISPER_INFORM" then
        outgoing = event == "CHAT_MSG_WHISPER_INFORM"
        id = WhisperId(sender, nil)
        tab, kind = "whispers", "whisper"
        chatType, target = "WHISPER", sender
    elseif event == "CHAT_MSG_BN_WHISPER" or event == "CHAT_MSG_BN_WHISPER_INFORM" then
        outgoing = event == "CHAT_MSG_BN_WHISPER_INFORM"
        id = WhisperId(sender, bnSender or sender)
        tab, kind = "whispers", "bn"
        chatType, target = "BN", sender
    elseif event == "CHAT_MSG_GUILD" then
        if not ns.Channels.IsWatched("GUILD") then
            return
        end
        id, tab, kind, chatType, channelKey = "channel:GUILD", "channels", "channel", "GUILD", "GUILD"
    elseif event == "CHAT_MSG_OFFICER" then
        if not ns.Channels.IsWatched("OFFICER") then
            return
        end
        id, tab, kind, chatType, channelKey = "channel:OFFICER", "channels", "channel", "OFFICER", "OFFICER"
    elseif event == "CHAT_MSG_PARTY" or event == "CHAT_MSG_PARTY_LEADER" then
        id, tab, kind, chatType = "group:PARTY", "groups", "group", "PARTY"
        if ns.Channels.IsWatched("PARTY") then
            -- Groups tab owns live party chat; Channels can also watch it.
        end
    elseif event == "CHAT_MSG_RAID" or event == "CHAT_MSG_RAID_LEADER" or event == "CHAT_MSG_RAID_WARNING" then
        id, tab, kind, chatType = "group:RAID", "groups", "group", "RAID"
    elseif event == "CHAT_MSG_INSTANCE_CHAT" or event == "CHAT_MSG_INSTANCE_CHAT_LEADER" then
        id, tab, kind, chatType = "group:INSTANCE", "groups", "group", "INSTANCE_CHAT"
    elseif event == "CHAT_MSG_SAY" then
        if not ns.Channels.IsWatched("SAY") then
            return
        end
        id, tab, kind, chatType, channelKey = "channel:SAY", "channels", "channel", "SAY", "SAY"
    elseif event == "CHAT_MSG_YELL" then
        if not ns.Channels.IsWatched("YELL") then
            return
        end
        id, tab, kind, chatType, channelKey = "channel:YELL", "channels", "channel", "YELL", "YELL"
    elseif event == "CHAT_MSG_CHANNEL" then
        channelKey = ChannelKeyFromEvent(select(4, ...), select(9, ...))
        channelIndex = Fn.Num(select(8, ...))
        if not channelKey or not ns.Channels.IsWatched(channelKey) then
            return
        end
        id, tab, kind, chatType = "channel:" .. channelKey, "channels", "channel", "CHANNEL"
        busy = ns.Channels.IsBusy(channelKey)
    else
        return
    end

    if not id then
        return
    end

    local me = Fn.PlayerName()
    if sender and me and lower(Fn.ShortName(sender) or "") == lower(me) then
        outgoing = true
    end

    info = {
        tab = tab,
        kind = kind,
        name = (kind == "whisper" or kind == "bn") and ((sender and Fn.ShortName(sender)) or sender or "Unknown") or (ns.Channels.DisplayName(channelKey or id) or id),
        chatType = chatType,
        target = target,
        channelKey = channelKey,
        channelIndex = channelIndex,
        bnetID = bnSender,
        guid = guid,
        class = Fn.ClassFromGUID(guid),
        busy = busy,
    }
    if tab == "groups" then
        if id == "group:PARTY" then
            info.name = "Party"
        elseif id == "group:RAID" then
            info.name = "Raid"
        else
            info.name = "Instance"
        end
    end

    local myClass
    if outgoing then
        local _, classFile = Fn.SafeCall(_G.UnitClass, "player")
        myClass = classFile
    end
    History.AddMessage(id, info, {
        t = time(),
        from = outgoing and (me or "You") or ((sender and Fn.ShortName(sender)) or sender or "Unknown"),
        text = text,
        outgoing = outgoing,
        class = outgoing and myClass or Fn.ClassFromGUID(guid),
        guid = guid,
    })

    local selected = ns.State.selected
    local windowOpen = ns.UI.IsShown and ns.UI.IsShown()
    if not outgoing and not (windowOpen and selected == id) then
        local urgent = true
        if busy then
            urgent = Fn.Mentioned(text)
        end
        if urgent or not busy then
            History.AddUnread(id, urgent)
        elseif busy then
            -- Count quiet traffic without treating it as an urgent mention.
            local store = Store()
            store.unread[id] = (store.unread[id] or 0) + 1
        end
    end

    -- Mirror watched party/raid/instance into Channels when those boxes are checked.
    if tab == "groups" then
        local mirrorKey = (id == "group:PARTY" and "PARTY") or (id == "group:RAID" and "RAID") or "INSTANCE"
        if ns.Channels.IsWatched(mirrorKey) then
            local mirrorId = "channel:" .. mirrorKey
            History.AddMessage(mirrorId, {
                tab = "channels",
                kind = "channel",
                name = ns.Channels.DisplayName(mirrorKey),
                chatType = chatType,
                channelKey = mirrorKey,
                busy = false,
            }, {
                t = time(),
                from = outgoing and (me or "You") or ((sender and Fn.ShortName(sender)) or sender or "Unknown"),
                text = text,
                outgoing = outgoing,
                class = Fn.ClassFromGUID(guid),
                guid = guid,
            })
            if not outgoing and not (windowOpen and selected == mirrorId) then
                History.AddUnread(mirrorId, true)
            end
        end
    end

    -- Ding only for incoming whispers. Spam is already dropped above.
    if not outgoing and (event == "CHAT_MSG_WHISPER" or event == "CHAT_MSG_BN_WHISPER") and not History.IsMuted(id) then
        Fn.PlayNotify()
    end

    Fn.ScheduleRefresh()
end
