--[[
    Xius Chat — Channels
    Inline watched-channel checklist bound to GetChannelList() and game chat events.
]]

local addonName, rootNS = ...
rootNS.Chat = rootNS.Chat or {}
local ns = rootNS.Chat

local Channels = ns.Channels
local Fn = ns.Fn

local type = type
local pcall = pcall
local tonumber = tonumber
local lower = string.lower
local gsub = string.gsub

Channels.joined = {}
Channels.joinedOrder = {}

Channels.GAME = {
    { key = "GUILD", name = "Guild", chatType = "GUILD", event = "CHAT_MSG_GUILD" },
    { key = "OFFICER", name = "Officer", chatType = "OFFICER", event = "CHAT_MSG_OFFICER" },
    { key = "PARTY", name = "Party", chatType = "PARTY", event = "CHAT_MSG_PARTY" },
    { key = "RAID", name = "Raid", chatType = "RAID", event = "CHAT_MSG_RAID" },
    { key = "INSTANCE", name = "Instance", chatType = "INSTANCE_CHAT", event = "CHAT_MSG_INSTANCE_CHAT" },
    { key = "SAY", name = "Say", chatType = "SAY", event = "CHAT_MSG_SAY" },
    { key = "YELL", name = "Yell", chatType = "YELL", event = "CHAT_MSG_YELL" },
}

Channels.BUSY = {
    GENERAL = true,
    TRADE = true,
    LOOKINGFORGROUP = true,
    LFG = true,
}

local ALIASES = {
    general = "GENERAL",
    trade = "TRADE",
    localdefense = "LOCALDEFENSE",
    ["local defense"] = "LOCALDEFENSE",
    worlddefense = "WORLDDEFENSE",
    ["world defense"] = "WORLDDEFENSE",
    lookingforgroup = "LOOKINGFORGROUP",
    ["looking for group"] = "LOOKINGFORGROUP",
    lfg = "LOOKINGFORGROUP",
    guild = "GUILD",
    officer = "OFFICER",
    party = "PARTY",
    raid = "RAID",
    instance = "INSTANCE",
    say = "SAY",
    yell = "YELL",
}

function Channels.NormalizeKey(name)
    name = Fn.Text(name)
    if not name then
        return nil
    end
    name = gsub(name, "^%d+%.%s*", "")
    name = gsub(name, "%s*%-.*$", "")
    local compact = lower(gsub(name, "%s+", ""))
    if ALIASES[lower(name)] then
        return ALIASES[lower(name)]
    end
    if ALIASES[compact] then
        return ALIASES[compact]
    end
    return compact ~= "" and compact:upper() or nil
end

function Channels.DisplayName(key)
    if not key then
        return "Channel"
    end
    for i = 1, #Channels.GAME do
        if Channels.GAME[i].key == key then
            return Channels.GAME[i].name
        end
    end
    local joined = Channels.joined[key]
    if joined and joined.name then
        return joined.name
    end
    if key == "GENERAL" then
        return "General"
    end
    if key == "TRADE" then
        return "Trade"
    end
    if key == "LOCALDEFENSE" then
        return "LocalDefense"
    end
    if key == "WORLDDEFENSE" then
        return "WorldDefense"
    end
    if key == "LOOKINGFORGROUP" then
        return "LookingForGroup"
    end
    return key
end

function Channels.IsBusy(key)
    return Channels.BUSY[key] and true or false
end

function Channels.IsWatched(key)
    if not key then
        return false
    end
    local map = Fn.WatchedMap()
    return map[key] and true or false
end

function Channels.SetWatched(key, watched)
    if not key then
        return
    end
    local map = Fn.WatchedMap()
    if watched then
        map[key] = true
        Channels.EnsureThread(key)
    else
        map[key] = nil
    end
    Fn.ScheduleRefresh()
end

function Channels.IndexFor(key)
    local joined = key and Channels.joined[key]
    if joined then
        return joined.index
    end
    if key and _G.GetChannelName then
        local index = Fn.SafeCall(_G.GetChannelName, Channels.DisplayName(key))
        if index and index > 0 then
            return index
        end
    end
    return nil
end

function Channels.EnsureThread(key)
    if not key or not ns.History or not ns.History.EnsureThread then
        return
    end
    local game
    for i = 1, #Channels.GAME do
        if Channels.GAME[i].key == key then
            game = Channels.GAME[i]
            break
        end
    end
    local chatType = game and game.chatType or "CHANNEL"
    ns.History.EnsureThread("channel:" .. key, {
        tab = "channels",
        kind = "channel",
        name = Channels.DisplayName(key),
        chatType = chatType,
        channelKey = key,
        channelIndex = Channels.IndexFor(key),
        busy = Channels.IsBusy(key),
        target = chatType == "CHANNEL" and Channels.IndexFor(key) or nil,
    })
end

function Channels.RefreshJoined()
    Channels.joined = {}
    Channels.joinedOrder = {}
    if type(_G.GetChannelList) ~= "function" then
        return
    end
    local packed = { pcall(_G.GetChannelList) }
    if not packed[1] then
        return
    end
    local i = 2
    while packed[i] ~= nil do
        local id = Fn.Num(packed[i]) or tonumber(packed[i])
        local name = Fn.Text(packed[i + 1])
        if name then
            local key = Channels.NormalizeKey(name)
            if key then
                Channels.joined[key] = {
                    key = key,
                    name = gsub(name, "%s*%-.*$", ""),
                    index = id,
                }
                Channels.joinedOrder[#Channels.joinedOrder + 1] = key
                if Channels.IsWatched(key) then
                    Channels.EnsureThread(key)
                end
            end
        end
        i = i + 3
    end
    for n = 1, #Channels.GAME do
        local key = Channels.GAME[n].key
        if Channels.IsWatched(key) then
            Channels.EnsureThread(key)
        end
    end
end

function Channels.Checklist()
    local groups = {
        { title = "Game / Group Channels", items = {} },
        { title = "World / Joined Channels", items = {} },
    }
    for i = 1, #Channels.GAME do
        local row = Channels.GAME[i]
        groups[1].items[#groups[1].items + 1] = {
            key = row.key,
            name = row.name,
            watched = Channels.IsWatched(row.key),
        }
    end
    local seen = {}
    for i = 1, #Channels.joinedOrder do
        local key = Channels.joinedOrder[i]
        if not seen[key] then
            seen[key] = true
            groups[2].items[#groups[2].items + 1] = {
                key = key,
                name = Channels.DisplayName(key),
                watched = Channels.IsWatched(key),
            }
        end
    end
    local defaults = { "GENERAL", "TRADE", "LOCALDEFENSE", "WORLDDEFENSE", "LOOKINGFORGROUP" }
    for i = 1, #defaults do
        local key = defaults[i]
        if not seen[key] then
            groups[2].items[#groups[2].items + 1] = {
                key = key,
                name = Channels.DisplayName(key),
                watched = Channels.IsWatched(key),
            }
        end
    end
    return groups
end

function Channels.OnLoaded()
    Channels.RefreshJoined()
end

function Channels.EnsureGroupThreads()
    if _G.IsInGroup and Fn.SafeCall(_G.IsInGroup) then
        ns.History.EnsureThread("group:PARTY", {
            tab = "groups",
            kind = "group",
            name = "Party",
            chatType = "PARTY",
        })
    end
    if _G.IsInRaid and Fn.SafeCall(_G.IsInRaid) then
        ns.History.EnsureThread("group:RAID", {
            tab = "groups",
            kind = "group",
            name = "Raid",
            chatType = "RAID",
        })
    end
    local inInstance = false
    local instanceCategory = _G.LE_PARTY_CATEGORY_INSTANCE
    if _G.IsInGroup and instanceCategory then
        inInstance = Fn.SafeCall(_G.IsInGroup, instanceCategory) and true or false
    end
    if inInstance then
        ns.History.EnsureThread("group:INSTANCE", {
            tab = "groups",
            kind = "group",
            name = "Instance",
            chatType = "INSTANCE_CHAT",
        })
    end
end
