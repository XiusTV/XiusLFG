--[[
    Xius LFG — Guild Blacklist (ns.GuildIgnore)
    Manages blacklisted guilds + reasons in XiusLFGDB.options.ignoredGuilds,
    filters matching listings, caches player guilds from /who, target,
    mouseover, and <Guild> tags, and sends formatted auto-replies when a
    blacklisted guild member whispers for an invite.
]]

local _, ns = ...

ns.GuildIgnore = ns.GuildIgnore or {}
local GuildIgnore = ns.GuildIgnore
local Fn = ns.Fn
local Const = ns.Const

local type = type
local pairs = pairs
local pcall = pcall
local tostring = tostring
local lower = string.lower
local gsub = string.gsub
local match = string.match
local sort = table.sort
local GetTime = GetTime

local REPLY_COOLDOWN = 120
local playerGuildCache = {}
local replyTimestamps = {}
local eventFrame = nil
local loaded = false

local function SafeText(value)
    if issecretvalue and issecretvalue(value) then
        return nil
    end
    return Fn.Text(value)
end

local function EnsureStore()
    local opts = Fn.OptionsDB()
    if type(opts.ignoredGuilds) ~= "table" then
        opts.ignoredGuilds = {}
    end
    return opts.ignoredGuilds
end

function GuildIgnore.Normalize(name)
    local text = SafeText(name)
    if not text then
        return nil, nil
    end
    text = gsub(text, "^%s*<?%s*(.-)%s*>?%s*$", "%1")
    text = gsub(text, "%s+", " ")
    if text == "" then
        return nil, nil
    end
    return lower(text), text
end

local function ToRecord(key, raw)
    if type(raw) == "table" then
        local name = SafeText(raw.name) or key
        local reason = SafeText(raw.reason) or ""
        return { key = key, name = name, reason = reason }
    elseif type(raw) == "string" then
        return { key = key, name = key, reason = SafeText(raw) or "" }
    elseif raw == true then
        return { key = key, name = key, reason = "" }
    end
    return nil
end

function GuildIgnore.Get(guildName)
    local key = GuildIgnore.Normalize(guildName)
    if not key then
        return nil
    end
    local store = EnsureStore()
    local raw = store[key]
    if raw == nil then
        return nil
    end
    return ToRecord(key, raw)
end

function GuildIgnore.Add(guildName, reason)
    local key, display = GuildIgnore.Normalize(guildName)
    if not key or not display then
        return false, "Enter a guild name."
    end
    local cleanReason = SafeText(reason) or ""
    cleanReason = gsub(cleanReason, "^%s*(.-)%s*$", "%1")
    local store = EnsureStore()
    store[key] = { name = display, reason = cleanReason }
    if ns.Browse and ns.Browse.Refresh then
        ns.Browse.Refresh(true)
    end
    return true, { key = key, name = display, reason = cleanReason }
end

function GuildIgnore.Remove(guildOrKey)
    local key = GuildIgnore.Normalize(guildOrKey)
    if not key then
        return false
    end
    local store = EnsureStore()
    if store[key] == nil then
        return false
    end
    store[key] = nil
    if ns.Browse and ns.Browse.Refresh then
        ns.Browse.Refresh(true)
    end
    return true
end

function GuildIgnore.List()
    local store = EnsureStore()
    local out = {}
    for key, raw in pairs(store) do
        if type(key) == "string" and key ~= "" then
            local rec = ToRecord(key, raw)
            if rec then
                out[#out + 1] = rec
            end
        end
    end
    sort(out, function(a, b)
        return lower(a.name) < lower(b.name)
    end)
    return out
end

function GuildIgnore.CachePlayerGuild(playerName, guildName)
    local cleanPlayer = Fn.NormalizeName(SafeText(playerName))
    local _, cleanGuild = GuildIgnore.Normalize(guildName)
    if not cleanPlayer or not cleanGuild then
        return
    end
    playerGuildCache[lower(cleanPlayer)] = cleanGuild
end

function GuildIgnore.GetPlayerGuild(playerName)
    local cleanPlayer = Fn.NormalizeName(SafeText(playerName))
    if not cleanPlayer then
        return nil
    end
    return playerGuildCache[lower(cleanPlayer)]
end

local function ExtractBracketGuild(text)
    text = SafeText(text)
    if not text then
        return nil
    end
    for tag in text:gmatch("<([^<>]+)>") do
        local rec = GuildIgnore.Get(tag)
        if rec then
            return rec
        end
    end
    return nil
end

function GuildIgnore.MatchListing(listing)
    if type(listing) ~= "table" then
        return nil
    end
    local g1 = SafeText(listing.guildName)
    if g1 then
        local rec = GuildIgnore.Get(g1)
        if rec then return rec end
    end
    local leader = type(listing.leader) == "table" and listing.leader or nil
    local g2 = leader and SafeText(leader.guildName)
    if g2 then
        local rec = GuildIgnore.Get(g2)
        if rec then return rec end
    end
    local pName = SafeText(listing.name) or (leader and SafeText(leader.name))
    if pName then
        local cached = GuildIgnore.GetPlayerGuild(pName)
        if cached then
            local rec = GuildIgnore.Get(cached)
            if rec then return rec end
        end
    end
    local note = SafeText(listing.listingComment) or SafeText(listing.comment)
    if note then
        local rec = ExtractBracketGuild(note)
        if rec then return rec end
    end
    return nil
end

function GuildIgnore.FormatReply(guildName, reason)
    local opts = Fn.OptionsDB()
    local tmpl = SafeText(opts.blacklistTemplate) or Const.DEFAULT_BLACKLIST_WHISPER
    local gText = SafeText(guildName) or ""
    local rText = SafeText(reason)
    if not rText or rText == "" then
        rText = Const.DEFAULT_BLACKLIST_REASON
    end
    local msg = gsub(tmpl, "%[guild%]", function() return gText end)
    msg = gsub(msg, "%[reason%]", function() return rText end)
    return msg
end

local function LooksLikeInviteRequest(text)
    local low = lower(text)
    return match(low, "%f[%a]inv%f[%A]") ~= nil
        or match(low, "%f[%a]invite%f[%A]") ~= nil
        or match(low, "%f[%a]join%f[%A]") ~= nil
        or match(low, "%f[%a]spot%f[%A]") ~= nil
        or match(low, "%f[%a]room%f[%A]") ~= nil
        or match(low, "%f[%a]lfg%f[%A]") ~= nil
end

local function SendAutoReply(target, text)
    if ns.Requests and type(ns.Requests.SendWhisper) == "function" then
        return ns.Requests.SendWhisper(target, text)
    end
    if _G.C_ChatInfo and type(_G.C_ChatInfo.SendChatMessage) == "function" then
        local ok = pcall(_G.C_ChatInfo.SendChatMessage, text, "WHISPER", nil, target)
        return ok
    end
    if type(_G.SendChatMessage) == "function" then
        local ok = pcall(_G.SendChatMessage, text, "WHISPER", nil, target)
        return ok
    end
    return false
end

function GuildIgnore.OnWhisper(message, sender)
    if not Fn.IsFeatureEnabled("guildIgnoreReply") then
        return false
    end
    local msg = SafeText(message)
    local target = SafeText(sender)
    if not msg or not target then
        return false
    end
    if not LooksLikeInviteRequest(msg) then
        return false
    end
    local rec = ExtractBracketGuild(msg)
    if not rec then
        local cachedGuild = GuildIgnore.GetPlayerGuild(target)
        if cachedGuild then
            rec = GuildIgnore.Get(cachedGuild)
        end
    end
    if not rec then
        return false
    end
    local senderKey = lower(Fn.NormalizeName(target) or target)
    local now = (GetTime and GetTime()) or 0
    local last = replyTimestamps[senderKey]
    if last and (now - last) < REPLY_COOLDOWN then
        return false
    end
    replyTimestamps[senderKey] = now
    local reply = GuildIgnore.FormatReply(rec.name, rec.reason)
    return SendAutoReply(target, reply), reply
end

local function ScanUnit(unit)
    if not (_G.UnitIsPlayer and _G.UnitName and _G.GetGuildInfo) then
        return
    end
    local okP, isPlayer = pcall(_G.UnitIsPlayer, unit)
    if not okP or (issecretvalue and issecretvalue(isPlayer)) or not isPlayer then
        return
    end
    local okN, name = pcall(_G.UnitName, unit)
    local okG, guild = pcall(_G.GetGuildInfo, unit)
    if okN and okG then
        GuildIgnore.CachePlayerGuild(name, guild)
    end
end

local function ScanWhoResults()
    if not (_G.C_FriendList and _G.C_FriendList.GetNumWhoResults and _G.C_FriendList.GetWhoInfo) then
        return
    end
    local okN, count = pcall(_G.C_FriendList.GetNumWhoResults)
    count = okN and Fn.Num(count) or 0
    for i = 1, count do
        local okI, info = pcall(_G.C_FriendList.GetWhoInfo, i)
        if okI and type(info) == "table" and not (issecretvalue and issecretvalue(info)) then
            GuildIgnore.CachePlayerGuild(info.fullName, info.fullGuildName)
        end
    end
end

function GuildIgnore.OnLoaded()
    if loaded then
        return
    end
    loaded = true
    EnsureStore()
    if not eventFrame and _G.CreateFrame then
        eventFrame = _G.CreateFrame("Frame")
        eventFrame:RegisterEvent("CHAT_MSG_WHISPER")
        eventFrame:RegisterEvent("WHO_LIST_UPDATE")
        eventFrame:RegisterEvent("PLAYER_TARGET_CHANGED")
        eventFrame:RegisterEvent("UPDATE_MOUSEOVER_UNIT")
        eventFrame:SetScript("OnEvent", function(_, event, arg1, arg2)
            if event == "CHAT_MSG_WHISPER" then
                GuildIgnore.OnWhisper(arg1, arg2)
            elseif event == "WHO_LIST_UPDATE" then
                ScanWhoResults()
            elseif event == "PLAYER_TARGET_CHANGED" then
                ScanUnit("target")
            elseif event == "UPDATE_MOUSEOVER_UNIT" then
                ScanUnit("mouseover")
            end
        end)
    end
end
