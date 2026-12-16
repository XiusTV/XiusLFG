--[[
    Xius LFG — Join / recruit whispers and party invites.
]]

local addonName, ns = ...

local Requests = ns.Requests
local Fn = ns.Fn
local Const = ns.Const

local type = type
local pcall = pcall
local pairs = pairs
local format = string.format
local gsub = string.gsub
local lower = string.lower

local SendChatMessageFn
local InChatMessagingLockdownFn
local InviteUnitFn

local function ChatSend(text, target)
    text = Fn.Text(text)
    target = Fn.Text(target)
    if not text or not target then
        return false
    end
    if InChatMessagingLockdownFn then
        local ok, locked = pcall(InChatMessagingLockdownFn)
        if ok and locked then
            Fn.Print("Chat is restricted; whisper not sent.")
            return false
        end
    end
    local send = SendChatMessageFn or _G.SendChatMessage
    if type(send) ~= "function" then
        return false
    end
    local ok = pcall(send, text, "WHISPER", nil, target)
    return ok and true or false
end

local function PlayerClassLabel()
    local _, classFile = _G.UnitClass("player")
    classFile = Fn.Text(classFile)
    if not classFile then
        return ""
    end
    if _G.LOCALIZED_CLASS_NAMES_MALE and _G.LOCALIZED_CLASS_NAMES_MALE[classFile] then
        return _G.LOCALIZED_CLASS_NAMES_MALE[classFile]
    end
    return classFile
end

local function PlayerLevel()
    local level = _G.UnitLevel("player")
    return Fn.Num(level) or 0
end

local function PlayerRoleLabel()
    if _G.C_LFGListRoles and _G.C_LFGListRoles.GetRoles then
        local ok, roles = pcall(_G.C_LFGListRoles.GetRoles)
        roles = ok and Fn.Readable(roles, "table") or nil
        if roles then
            if Fn.Readable(roles.tank, "boolean") == true then
                return "Tank"
            end
            if Fn.Readable(roles.healer, "boolean") == true then
                return "Healer"
            end
            if Fn.Readable(roles.dps, "boolean") == true then
                return "DPS"
            end
        end
    end
    local assigned = Fn.Text(Fn.SafeCall(_G.UnitGroupRolesAssigned, "player"))
    if assigned == "TANK" then
        return "Tank"
    end
    if assigned == "HEALER" then
        return "Healer"
    end
    return "DPS"
end

local function PlayerLocation()
    if _G.GetRealZoneText then
        return Fn.Text(_G.GetRealZoneText()) or ""
    end
    return ""
end

local NormalizeName = Fn.NormalizeName

local function ActivityLabel(entry, activity)
    activity = Fn.Text(activity)
    if activity then
        return activity
    end
    if type(entry) == "table" then
        if Fn.Text(entry.activity) then
            return entry.activity
        end
        if type(entry.activities) == "table" and entry.activities[1] then
            return Fn.Text(entry.activities[1]) or ""
        end
        if Fn.Text(entry.title) then
            return entry.title
        end
    end
    return ""
end

local function GroupSize(entry)
    if type(entry) ~= "table" then
        return 1
    end
    local n = Fn.Num(entry.memberCount) or Fn.Num(entry.numMembers)
    if n and n > 0 then
        return n
    end
    if entry.isGroup then
        return 2
    end
    return 1
end

local function BuildTokenMap(entry, activityOverride, usePlayerIdentity)
    local entryArea = type(entry) == "table" and Fn.Text(entry.areaName) or nil
    local level, class, role
    if usePlayerIdentity then
        level = tostring(PlayerLevel())
        class = PlayerClassLabel()
        role = PlayerRoleLabel()
    else
        local offered = type(entry) == "table" and entry.roles
        if type(offered) == "table" then
            if offered.TANK then
                role = "tank"
            elseif offered.HEALER then
                role = "heals"
            else
                role = "dps"
            end
        end
        level = tostring((type(entry) == "table" and Fn.Num(entry.level)) or PlayerLevel())
        class = (type(entry) == "table" and Fn.Text(entry.className or entry.class)) or PlayerClassLabel()
        role = role or PlayerRoleLabel()
    end
    return {
        level = level,
        class = class,
        role = role,
        activity = ActivityLabel(entry, activityOverride),
        location = usePlayerIdentity and PlayerLocation() or (entryArea or PlayerLocation()),
        groupsize = tostring(GroupSize(entry)),
    }
end

function Requests.FormatInvite(template, entry, activityOverride, usePlayerIdentity)
    template = Fn.Text(template)
    if not template then
        template = Const.DEFAULT_INVITE
    end
    local tokens = BuildTokenMap(entry, activityOverride, usePlayerIdentity)
    local out = template
    for key, value in pairs(tokens) do
        out = gsub(out, "%[" .. key .. "%]", value or "")
    end
    return out
end

function Requests.BuildMessage(kind, entry, activityOverride)
    kind = lower(Fn.Text(kind) or "join")
    local opts = Fn.OptionsDB()
    if kind == "recruit" or kind == "invite" then
        local tpl = Fn.Text(opts.recruitTemplate) or Const.DEFAULT_RECRUIT
        return Requests.FormatInvite(tpl, entry, activityOverride, false)
    end
    local tpl = Fn.Text(opts.inviteTemplate) or Const.DEFAULT_INVITE
    return Requests.FormatInvite(tpl, entry, activityOverride, true)
end

function Requests.SendWhisper(target, message)
    return ChatSend(message, NormalizeName(target))
end

function Requests.InvitePlayer(playerName, entry, activityOverride)
    playerName = NormalizeName(playerName)
    if not playerName then
        return false
    end
    local invite = InviteUnitFn or _G.InviteUnit
    if type(invite) ~= "function" then
        return false
    end
    if _G.C_PartyInfo then
        if _G.C_PartyInfo.IsPartyFull and _G.C_PartyInfo.IsPartyFull() then
            Fn.Print("Your party is full.")
            return false
        end
        if _G.C_PartyInfo.CanInvite and not _G.C_PartyInfo.CanInvite() then
            Fn.Print("You cannot invite right now.")
            return false
        end
    end
    local ok = pcall(invite, playerName)
    if not ok then
        return false
    end
    if Fn.IsFeatureEnabled("inviteWhisper") then
        local msg = Requests.BuildMessage("recruit", entry, activityOverride)
        Requests.SendWhisper(playerName, msg)
    end
    return true
end

function Requests.Start(entry)
    if type(entry) ~= "table" then
        return false
    end
    local leader = entry.leader
    local target = type(leader) == "table" and Fn.Text(leader.name) or Fn.Text(entry.name)
    if not target then
        Fn.Print("No group leader to whisper.")
        return false
    end
    local msg = Requests.BuildMessage("join", entry)
    local sent = Requests.SendWhisper(target, msg)
    if sent and ns.Whispers and ns.Whispers.RecordOutgoing then
        ns.Whispers.RecordOutgoing(target, msg, entry)
    end
    if not sent then
        return false
    end
    return true
end

function Requests.OnLoaded()
    if _G.C_ChatInfo then
        SendChatMessageFn = _G.C_ChatInfo.SendChatMessage
        InChatMessagingLockdownFn = _G.C_ChatInfo.InChatMessagingLockdown
    end
    InviteUnitFn = (_G.C_PartyInfo and _G.C_PartyInfo.InviteUnit) or _G.InviteUnit
end

Requests.OnLoaded()