--[[
    Xius Chat — Core
    Namespace, secret-safe helpers, SavedVariables, slash/keybind, and event capture.
    Requires XiusCore. Default Blizzard chat is never replaced or filtered.
]]

local addonName, rootNS = ...
rootNS.Chat = rootNS.Chat or {}
local ns = rootNS.Chat

ns.Const = ns.Const or {}
ns.State = ns.State or {}
ns.Fn = ns.Fn or {}
ns.History = ns.History or {}
ns.Channels = ns.Channels or {}
ns.UI = ns.UI or {}
ns.Options = ns.Options or {}

local Const = ns.Const
local State = ns.State
local Fn = ns.Fn

local type = type
local pairs = pairs
local pcall = pcall
local tostring = tostring
local time = time
local lower = string.lower
local gsub = string.gsub
local match = string.match
local find = string.find
local CreateFrame = CreateFrame
local InCombatLockdown = InCombatLockdown
local GetTime = GetTime

Const.ADDON = addonName
Const.TITLE = "Xius Chat"
Const.VERSION = "1.0.0"
Const.PREFIX = "|cffFFD100Xius Chat:|r "

Const.DEFAULTS = {
    enabled = true,
    historyLimit = 200,
    fontSize = 13,
    scale = 1.0,
    sound = true,
    spamFilter = true,
    quickReply = true,
    shareAcrossChars = false,
    floating = true,
    showTimestamps = true,
    watched = {
        GUILD = true,
        PARTY = true,
        RAID = true,
        GENERAL = true,
    },
}

Const.CHAR_DEFAULTS = {
    tab = "whispers",
    selected = nil,
    pos = nil,
    watched = nil,
}

Const.CHAT_EVENTS = {
    "CHAT_MSG_WHISPER",
    "CHAT_MSG_WHISPER_INFORM",
    "CHAT_MSG_BN_WHISPER",
    "CHAT_MSG_BN_WHISPER_INFORM",
    "CHAT_MSG_GUILD",
    "CHAT_MSG_OFFICER",
    "CHAT_MSG_PARTY",
    "CHAT_MSG_PARTY_LEADER",
    "CHAT_MSG_RAID",
    "CHAT_MSG_RAID_LEADER",
    "CHAT_MSG_RAID_WARNING",
    "CHAT_MSG_INSTANCE_CHAT",
    "CHAT_MSG_INSTANCE_CHAT_LEADER",
    "CHAT_MSG_SAY",
    "CHAT_MSG_YELL",
    "CHAT_MSG_CHANNEL",
}

State.db = nil
State.char = nil
State.loaded = false
State.coreOk = false
State.capturing = false
State.refreshQueued = false
State.playerName = nil
State.spam = {}
State.lastNotify = 0

---------------------------------------------------------------------------
-- Secret / readable guards
---------------------------------------------------------------------------

function Fn.Hidden(value)
    local core = _G.XiusCore or _G.XiusUI
    if type(core) == "table" and type(core.Hidden) == "function" then
        local ok, hidden = pcall(core.Hidden, core, value)
        if ok then
            return hidden and true or false
        end
    end
    if _G.issecretvalue then
        local ok, secret = pcall(_G.issecretvalue, value)
        if ok and secret then
            return true
        end
    end
    if _G.issecrettable then
        local ok, secret = pcall(_G.issecrettable, value)
        if ok and secret then
            return true
        end
    end
    return false
end

function Fn.Readable(value, expectedType)
    if Fn.Hidden(value) then
        return nil
    end
    if expectedType and type(value) ~= expectedType then
        return nil
    end
    return value
end

function Fn.Text(value)
    value = Fn.Readable(value, "string")
    if not value or not match(value, "%S") then
        return nil
    end
    return value
end

function Fn.Num(value)
    value = Fn.Readable(value, "number")
    if not value or value ~= value then
        return nil
    end
    return value
end

function Fn.SafeCall(fn, ...)
    if type(fn) ~= "function" then
        return nil
    end
    local ok, a, b, c, d, e, f, g, h = pcall(fn, ...)
    if not ok then
        return nil
    end
    return Fn.Readable(a), Fn.Readable(b), Fn.Readable(c), Fn.Readable(d), Fn.Readable(e), Fn.Readable(f), Fn.Readable(g), Fn.Readable(h)
end

function Fn.InCombatLocked()
    if type(InCombatLockdown) ~= "function" then
        return false
    end
    local ok, locked = pcall(InCombatLockdown)
    if not ok or Fn.Hidden(locked) then
        return true
    end
    return locked and true or false
end

function Fn.ChatLocked()
    if Fn.InCombatLocked() then
        return true
    end
    local info = _G.C_ChatInfo
    if info and type(info.InChatMessagingLockdown) == "function" then
        local ok, locked = pcall(info.InChatMessagingLockdown)
        if ok and not Fn.Hidden(locked) and locked then
            return true
        end
    end
    return false
end

function Fn.Print(msg)
    local frame = _G.DEFAULT_CHAT_FRAME
    if type(frame) == "table" and frame.AddMessage then
        frame:AddMessage(Const.PREFIX .. tostring(msg or ""))
    end
end

function Fn.NormalizeName(name)
    name = Fn.Text(name)
    if not name then
        return nil
    end
    if _G.Ambiguate then
        local ok, short = pcall(_G.Ambiguate, name, "none")
        if ok and Fn.Text(short) then
            name = short
        end
    end
    return name
end

function Fn.ShortName(name)
    name = Fn.NormalizeName(name)
    if not name then
        return nil
    end
    return gsub(name, "%-.*$", "")
end

function Fn.PlayerName()
    if State.playerName then
        return State.playerName
    end
    local name = Fn.SafeCall(_G.UnitName, "player")
    name = Fn.ShortName(name)
    if name then
        State.playerName = name
    end
    return name
end

function Fn.ClassColor(classFile)
    classFile = Fn.Text(classFile)
    local colors = _G.CUSTOM_CLASS_COLORS or _G.RAID_CLASS_COLORS
    if classFile and type(colors) == "table" and type(colors[classFile]) == "table" then
        local c = colors[classFile]
        return c.r or 1, c.g or 1, c.b or 1
    end
    if classFile and _G.GetClassColor then
        local r, g, b = Fn.SafeCall(_G.GetClassColor, classFile)
        if r then
            return r, g or 1, b or 1
        end
    end
    return 1, 0.82, 0
end

function Fn.ClassFromGUID(guid)
    guid = Fn.Text(guid)
    if not guid then
        return nil
    end
    if _G.GetPlayerInfoByGUID then
        local _, classFile = Fn.SafeCall(_G.GetPlayerInfoByGUID, guid)
        return Fn.Text(classFile)
    end
    return nil
end

---------------------------------------------------------------------------
-- SavedVariables
---------------------------------------------------------------------------

local function CopyDefaults(src, dest)
    if type(src) ~= "table" then
        return dest
    end
    dest = dest or {}
    for key, value in pairs(src) do
        if type(value) == "table" then
            if type(dest[key]) ~= "table" then
                dest[key] = {}
            end
            CopyDefaults(value, dest[key])
        elseif dest[key] == nil then
            dest[key] = value
        end
    end
    return dest
end

function Fn.EnsureAccountDB()
    if type(_G.XiusLFGDB) ~= "table" then
        _G.XiusLFGDB = {}
    end
    if type(_G.XiusLFGDB.chat) ~= "table" then
        _G.XiusLFGDB.chat = {}
    end
    local db = _G.XiusLFGDB.chat
    -- One-time, non-destructive migration from legacy standalone XiusChatDB
    if not db._migrated then
        local legacy = _G.XiusChatDB
        if type(legacy) == "table" and next(legacy) ~= nil then
            CopyDefaults(legacy, db)
        end
        db._migrated = true
    end
    CopyDefaults(Const.DEFAULTS, db)
    if type(db.watched) ~= "table" then
        db.watched = {}
        CopyDefaults(Const.DEFAULTS.watched, db.watched)
    end
    if type(db.history) ~= "table" then
        db.history = { threads = {}, drafts = {}, pins = {}, mutes = {}, unread = {} }
    end
    State.db = db
    return db
end

function Fn.EnsureCharDB()
    if type(_G.XiusLFGCharDB) ~= "table" then
        _G.XiusLFGCharDB = {}
    end
    if type(_G.XiusLFGCharDB.chat) ~= "table" then
        _G.XiusLFGCharDB.chat = {}
    end
    local db = _G.XiusLFGCharDB.chat
    -- One-time, non-destructive migration from legacy standalone XiusChatCharDB
    if not db._migrated then
        local legacy = _G.XiusChatCharDB
        if type(legacy) == "table" and next(legacy) ~= nil then
            CopyDefaults(legacy, db)
        end
        db._migrated = true
    end
    CopyDefaults(Const.CHAR_DEFAULTS, db)
    if type(db.history) ~= "table" then
        db.history = { threads = {}, drafts = {}, pins = {}, mutes = {}, unread = {} }
    end
    State.char = db
    return db
end

function Fn.Settings()
    return Fn.EnsureAccountDB()
end

function Fn.IsEnabled()
    return Fn.Settings().enabled ~= false
end

function Fn.ShareGlobal()
    return Fn.Settings().shareAcrossChars and true or false
end

function Fn.Store()
    if Fn.ShareGlobal() then
        return Fn.EnsureAccountDB().history
    end
    return Fn.EnsureCharDB().history
end

function Fn.WatchedMap()
    if Fn.ShareGlobal() then
        local db = Fn.EnsureAccountDB()
        if type(db.watched) ~= "table" then
            db.watched = {}
        end
        return db.watched
    end
    local char = Fn.EnsureCharDB()
    if type(char.watched) ~= "table" then
        char.watched = {}
        CopyDefaults(Const.DEFAULTS.watched, char.watched)
    end
    return char.watched
end

function Fn.HistoryLimit()
    local n = Fn.Num(Fn.Settings().historyLimit) or 200
    if n < 50 then
        n = 50
    end
    if n > 1000 then
        n = 1000
    end
    return n
end

---------------------------------------------------------------------------
-- Capture / send
---------------------------------------------------------------------------

function Fn.IsSpam(sender, text)
    if not Fn.Settings().spamFilter then
        return false
    end
    sender = Fn.ShortName(sender) or "?"
    text = Fn.Text(text)
    if not text then
        return true
    end
    local now = time()
    local key = lower(sender)
    local prev = State.spam[key]
    if prev and prev.text == text and (now - prev.t) < 8 then
        return true
    end
    State.spam[key] = { text = text, t = now }
    if match(text, "^(.)%1%1%1%1%1%1%1+$") then
        return true
    end
    return false
end

function Fn.Mentioned(text)
    text = Fn.Text(text)
    local me = Fn.PlayerName()
    if not text or not me then
        return false
    end
    local hay = lower(text)
    local needle = lower(me)
    if find(hay, "@" .. needle, 1, true) then
        return true
    end
    if find(hay, needle, 1, true) then
        return true
    end
    return false
end

function Fn.PlayNotify()
    if not Fn.Settings().sound then
        return
    end
    local now = GetTime and GetTime() or 0
    if (now - (State.lastNotify or 0)) < 1.5 then
        return
    end
    State.lastNotify = now
    local kit = _G.SOUNDKIT and (_G.SOUNDKIT.TELL_MESSAGE or _G.SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
    if kit and _G.PlaySound then
        pcall(_G.PlaySound, kit)
    end
end

function Fn.ScheduleRefresh()
    if State.refreshQueued then
        return
    end
    State.refreshQueued = true
    local function Go()
        State.refreshQueued = false
        if ns.UI and ns.UI.Refresh then
            ns.UI.Refresh()
        end
    end
    if _G.C_Timer and _G.C_Timer.After then
        _G.C_Timer.After(0.05, Go)
    else
        Go()
    end
end

-- UTF-8 & WoW hyperlink/escape-safe message splitter (<= 255 bytes per chunk)
local function IsUtf8Continuation(b)
    return b ~= nil and b >= 0x80 and b < 0xC0
end

local function Ut8CharEnd(str, pos)
    local p = pos
    while IsUtf8Continuation(string.byte(str, p + 1)) do
        p = p + 1
    end
    return p
end

local function HyperlinkEnd(str, pos)
    local _, h1 = find(str, "|h", pos + 2, true)
    if not h1 then
        return nil
    end
    local _, h2 = find(str, "|h", h1 + 1, true)
    return h2
end

local function EscapeEnd(str, pos)
    local nextChar = string.sub(str, pos + 1, pos + 1)
    if nextChar == "c" then
        local _, ce = find(str, "^|c%x%x%x%x%x%x%x%x", pos)
        if not ce then
            _, ce = find(str, "^|cn[^:|]*:", pos)
        end
        if not ce then
            return nil
        end
        if string.sub(str, ce + 1, ce + 2) == "|H" then
            local he = HyperlinkEnd(str, ce + 1)
            if he and string.sub(str, he + 1, he + 2) == "|r" then
                return he + 2
            end
            return he or ce
        end
        return ce
    elseif nextChar == "H" then
        return HyperlinkEnd(str, pos)
    elseif nextChar == "T" then
        local _, e = find(str, "|t", pos + 2, true)
        return e
    elseif nextChar == "A" then
        local _, e = find(str, "|a", pos + 2, true)
        return e
    elseif nextChar == "K" then
        local _, e = find(str, "|k", pos + 2, true)
        return e
    elseif nextChar == "|" or nextChar == "n" or nextChar == "r" then
        return pos + 1
    end
    return nil
end

local function NextTokenEnd(str, pos)
    local _, spEnd = find(str, "^%s+", pos)
    if spEnd then
        return spEnd, true
    end
    local b = string.byte(str, pos)
    if b == 124 then -- '|'
        local esc = EscapeEnd(str, pos)
        if esc then
            return esc, false
        end
    end
    return Ut8CharEnd(str, pos), false
end

function Fn.SplitMessage(text, maxBytes)
    maxBytes = maxBytes or 255
    if type(text) ~= "string" or #text <= maxBytes then
        return { text or "" }
    end
    local chunks = {}
    local len = #text
    local startPos = 1
    local lastSpaceStart = nil
    local lastSpaceEnd = nil
    local pos = 1
    while pos <= len do
        local tokEnd, isSpace = NextTokenEnd(text, pos)
        if (tokEnd - startPos + 1) <= maxBytes then
            if isSpace and pos > startPos then
                lastSpaceStart = pos
                lastSpaceEnd = tokEnd
            end
            pos = tokEnd + 1
        elseif pos == startPos then
            -- Single token longer than maxBytes: emit intact rather than corrupting link/UTF-8
            chunks[#chunks + 1] = string.sub(text, startPos, tokEnd)
            local _, skipSp = find(text, "^%s+", tokEnd + 1)
            startPos = skipSp and (skipSp + 1) or (tokEnd + 1)
            lastSpaceStart, lastSpaceEnd = nil, nil
            pos = startPos
        elseif isSpace then
            chunks[#chunks + 1] = string.sub(text, startPos, pos - 1)
            startPos = tokEnd + 1
            lastSpaceStart, lastSpaceEnd = nil, nil
            pos = startPos
        elseif lastSpaceStart then
            chunks[#chunks + 1] = string.sub(text, startPos, lastSpaceStart - 1)
            startPos = lastSpaceEnd + 1
            lastSpaceStart, lastSpaceEnd = nil, nil
        else
            chunks[#chunks + 1] = string.sub(text, startPos, pos - 1)
            startPos = pos
            lastSpaceStart, lastSpaceEnd = nil, nil
        end
    end
    if startPos <= len then
        chunks[#chunks + 1] = string.sub(text, startPos, len)
    end
    return chunks
end

local function SendSingleChunk(thread, chunk)
    local kind = thread.kind
    if kind == "bn" then
        local id = Fn.Num(thread.bnetID)
        if not id then
            Fn.Print("Battle.net friend id is missing.")
            return false
        end
        local sent = false
        if _G.C_BattleNet and type(_G.C_BattleNet.SendWhisper) == "function" then
            sent = pcall(_G.C_BattleNet.SendWhisper, id, chunk)
        end
        if not sent and type(_G.BNSendWhisper) == "function" then
            sent = pcall(_G.BNSendWhisper, id, chunk)
        end
        return sent and true or false
    end
    local chatType = thread.chatType or "SAY"
    local target = thread.target
    if chatType == "CHANNEL" then
        target = thread.channelIndex or (ns.Channels.IndexFor and ns.Channels.IndexFor(thread.channelKey))
        if not target then
            Fn.Print("That channel is not joined.")
            return false
        end
    end
    local core = _G.XiusCore or _G.XiusUI
    if core and type(core.SendChat) == "function" then
        local ok, result = pcall(core.SendChat, core, chunk, chatType, target)
        if ok and result then
            return true
        end
    end
    local send = (_G.C_ChatInfo and _G.C_ChatInfo.SendChatMessage) or _G.SendChatMessage
    if type(send) == "function" then
        return pcall(send, chunk, chatType, nil, target) and true or false
    end
    return false
end

function Fn.Send(thread, text)
    text = Fn.Text(text)
    if not thread or not text then
        return false
    end
    if Fn.ChatLocked() then
        State.outgoingQueue = State.outgoingQueue or {}
        if #State.outgoingQueue < 20 then
            State.outgoingQueue[#State.outgoingQueue + 1] = {
                thread = thread,
                text = text,
                queuedAt = time(),
            }
            Fn.Print("Chat is restricted — message queued and will send after lockdown.")
            return true
        end
        Fn.Print("Chat is restricted and outgoing queue is full.")
        return false
    end
    local chunks = Fn.SplitMessage(text, 255)
    local okAny = false
    for i = 1, #chunks do
        local chunk = chunks[i]
        if type(chunk) == "string" and chunk ~= "" then
            if SendSingleChunk(thread, chunk) then
                okAny = true
            end
        end
    end
    return okAny
end

function Fn.FlushOutgoingQueue()
    local q = State.outgoingQueue
    if type(q) ~= "table" or #q == 0 or Fn.ChatLocked() then
        return
    end
    local item = table.remove(q, 1)
    if item and item.thread and item.text then
        Fn.Send(item.thread, item.text)
    end
    if #q > 0 and _G.C_Timer and _G.C_Timer.After then
        _G.C_Timer.After(0.25, Fn.FlushOutgoingQueue)
    end
end

local notFoundPattern = nil
local function MatchPlayerNotFound(sysMsg)
    if not notFoundPattern then
        local raw = Fn.Text(_G.ERR_CHAT_PLAYER_NOT_FOUND_S)
        if raw then
            local esc = gsub(raw, "([%(%)%.%%%+%-%*%?%[%]%^%$])", "%%%1")
            notFoundPattern = "^" .. gsub(esc, "%%%%s", "(.+)") .. "$"
        else
            notFoundPattern = "^No player named '(.+)' is currently playing%.$"
        end
    end
    return string.match(sysMsg, notFoundPattern)
end

function Fn.IgnoreSender(thread, sender)
    sender = Fn.NormalizeName(sender) or (thread and thread.name)
    if not sender then
        return
    end
    if thread and thread.kind == "bn" and thread.bnetID then
        if _G.C_BattleNet and type(_G.C_BattleNet.SetBlocked) == "function" then
            pcall(_G.C_BattleNet.SetBlocked, thread.bnetID, true)
            Fn.Print("Blocked " .. sender .. ".")
            return
        end
        if type(_G.BNSetBlocked) == "function" then
            pcall(_G.BNSetBlocked, thread.bnetID, true)
            Fn.Print("Blocked " .. sender .. ".")
            return
        end
    end
    if _G.C_FriendList and type(_G.C_FriendList.AddIgnore) == "function" then
        pcall(_G.C_FriendList.AddIgnore, sender)
        Fn.Print("Ignored " .. sender .. ".")
        return
    end
    if _G.C_FriendList and type(_G.C_FriendList.AddOrDelIgnore) == "function" then
        pcall(_G.C_FriendList.AddOrDelIgnore, sender)
        Fn.Print("Ignored " .. sender .. ".")
    end
end

function Fn.CopyText(text)
    text = Fn.Text(text) or ""
    if type(_G.CopyToClipboard) == "function" then
        pcall(_G.CopyToClipboard, text, true)
        Fn.Print("Copied to clipboard.")
        return
    end
    Fn.Print(text)
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------

local eventFrame

local function RegisterCapture()
    if not eventFrame then
        return
    end
    if State.capturing or not Fn.IsEnabled() then
        return
    end
    for i = 1, #Const.CHAT_EVENTS do
        pcall(eventFrame.RegisterEvent, eventFrame, Const.CHAT_EVENTS[i])
    end
    State.capturing = true
end

local function UnregisterCapture()
    if not eventFrame or not State.capturing then
        return
    end
    for i = 1, #Const.CHAT_EVENTS do
        pcall(eventFrame.UnregisterEvent, eventFrame, Const.CHAT_EVENTS[i])
    end
    State.capturing = false
end

local function WantsLFGWhispers()
    return rootNS.Fn and rootNS.Fn.IsFeatureEnabled and rootNS.Fn.IsFeatureEnabled("whisperList") and true or false
end

function Fn.ApplyEnabled()
    if Fn.IsEnabled() then
        RegisterCapture()
    else
        UnregisterCapture()
        if eventFrame and WantsLFGWhispers() then
            pcall(eventFrame.RegisterEvent, eventFrame, "CHAT_MSG_WHISPER")
            pcall(eventFrame.RegisterEvent, eventFrame, "CHAT_MSG_WHISPER_INFORM")
        end
        if ns.UI and ns.UI.Hide then
            ns.UI.Hide()
        end
    end
    if ns.UI and ns.UI.ApplySettings then
        ns.UI.ApplySettings()
    end
end

local function OnChatEvent(event, ...)
    if Fn.IsEnabled() and ns.History and ns.History.Ingest then
        ns.History.Ingest(event, ...)
    end
    if (event == "CHAT_MSG_WHISPER" or event == "CHAT_MSG_WHISPER_INFORM")
        and rootNS.Whispers and rootNS.Whispers.OnChatEvent then
        rootNS.Whispers.OnChatEvent(event, ...)
    end
end

function ns.OnLoaded()
    if State.loaded then
        return
    end
    Fn.EnsureAccountDB()
    Fn.EnsureCharDB()
    State.loaded = true
    if ns.History.OnLoaded then
        ns.History.OnLoaded()
    end
    if ns.Channels.OnLoaded then
        ns.Channels.OnLoaded()
    end
end

function ns.OnLogin()
    if not State.loaded then
        ns.OnLoaded()
    end
    Fn.PlayerName()
    Fn.ApplyEnabled()
    if ns.Channels.RefreshJoined then
        ns.Channels.RefreshJoined()
    end
end

local function OnEvent(_, event, ...)
    if event == "PLAYER_LOGOUT" then
        if ns.UI.SaveDraft then
            ns.UI.SaveDraft()
        end
        return
    end
    if event == "CHANNEL_UI_UPDATE" or event == "CHANNEL_COUNT_UPDATE" or event == "CHAT_MSG_CHANNEL_NOTICE" then
        if ns.Channels.RefreshJoined then
            ns.Channels.RefreshJoined()
        end
        Fn.ScheduleRefresh()
        return
    end
    if event == "FRIENDLIST_UPDATE" or event == "BN_FRIEND_INFO_CHANGED" or event == "GROUP_ROSTER_UPDATE" or event == "GUILD_ROSTER_UPDATE" then
        Fn.ScheduleRefresh()
        return
    end
    if event == "PLAYER_ENTERING_WORLD" then
        if ns.UI.UpdateLauncher then
            ns.UI.UpdateLauncher()
            if _G.C_Timer and _G.C_Timer.After and not State.launcherWorldRetry then
                State.launcherWorldRetry = true
                _G.C_Timer.After(0.25, function()
                    State.launcherWorldRetry = nil
                    ns.UI.UpdateLauncher()
                end)
            end
        end
        return
    end
    if event == "PLAYER_REGEN_ENABLED" or event == "ADDON_RESTRICTION_STATE_CHANGED" then
        if event == "PLAYER_REGEN_ENABLED" and State.pendingLauncherUpdate and ns.UI.UpdateLauncher then
            ns.UI.UpdateLauncher()
        end
        if not Fn.ChatLocked() then
            if ns.History and ns.History.ReplayLockdownLines then
                ns.History.ReplayLockdownLines()
            end
            Fn.FlushOutgoingQueue()
        end
        Fn.ScheduleRefresh()
        return
    end
    if event == "CHAT_MSG_SYSTEM" then
        local sysMsg = Fn.Text(select(1, ...))
        if sysMsg and ns.History and ns.History.MarkLastOutgoingFailed then
            local missingName = MatchPlayerNotFound(sysMsg)
            if missingName then
                ns.History.MarkLastOutgoingFailed(missingName)
            end
        end
        return
    end
    if find(event, "^CHAT_MSG_") then
        OnChatEvent(event, ...)
    end
end

---------------------------------------------------------------------------
-- Core registration / slash / bind
---------------------------------------------------------------------------

function Fn.CoreLoaded()
    if _G.XiusCore and _G.XiusCore.isCore then
        return true
    end
    if _G.XiusUI and _G.XiusUI.isCore then
        return true
    end
    return (_G.XiusCoreSettingsLib or _G.XiusUISettingsLib) and true or false
end

function Fn.RegisterWithCore()
    -- Options are integrated under XiusLFG's "LFG | Chat" sidebar page;
    -- do not register a duplicate standalone "Chat" sidebar entry.
    State.coreOk = Fn.CoreLoaded()
    return State.coreOk
end

local function SlashHandler(msg)
    msg = lower(gsub(tostring(msg or ""), "^%s+", ""))
    if msg == "corner" and ns.UI.PrintLauncherStatus then
        ns.UI.PrintLauncherStatus()
        return
    end
    if msg == "options" or msg == "config" or msg == "settings" then
        if ns.Options.Open then
            ns.Options.Open()
        end
        return
    end
    if ns.UI.Toggle then
        ns.UI.Toggle()
    end
end

if _G.SLASH_XIUSCHAT1 == nil then
    _G.SLASH_XIUSCHAT1 = "/xchat"
end
if _G.SLASH_XIUSCHAT2 == nil then
    _G.SLASH_XIUSCHAT2 = "/xiuschat"
end
if type(_G.SlashCmdList) == "table" and _G.SlashCmdList.XIUSCHAT == nil then
    _G.SlashCmdList.XIUSCHAT = SlashHandler
end

_G.BINDING_HEADER_XIUSCHAT = "Xius Chat"
_G.BINDING_NAME_XIUSCHAT_TOGGLE = "Toggle XiusChat"
_G.XiusChat_Toggle = function()
    if ns.UI.Toggle then
        ns.UI.Toggle()
    end
end

eventFrame = CreateFrame("Frame")
eventFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
eventFrame:RegisterEvent("PLAYER_LOGOUT")
eventFrame:RegisterEvent("CHANNEL_UI_UPDATE")
eventFrame:RegisterEvent("CHANNEL_COUNT_UPDATE")
eventFrame:RegisterEvent("CHAT_MSG_CHANNEL_NOTICE")
eventFrame:RegisterEvent("FRIENDLIST_UPDATE")
eventFrame:RegisterEvent("BN_FRIEND_INFO_CHANGED")
eventFrame:RegisterEvent("GROUP_ROSTER_UPDATE")
eventFrame:RegisterEvent("GUILD_ROSTER_UPDATE")
eventFrame:RegisterEvent("PLAYER_REGEN_ENABLED")
pcall(eventFrame.RegisterEvent, eventFrame, "ADDON_RESTRICTION_STATE_CHANGED")
pcall(eventFrame.RegisterEvent, eventFrame, "CHAT_MSG_SYSTEM")
eventFrame:SetScript("OnEvent", OnEvent)
