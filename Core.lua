--[[
    Xius LFG â€” Core
    Namespace, secret-safe reads, SavedVariables, XiusCore registration,
    and /xlfg slash commands. Requires XiusCore (Dependencies).
]]

local addonName, ns = ...

-- Transition guard so a legacy standalone XiusChat won't double-register.
_G.XiusLFG = _G.XiusLFG or {}
_G.XiusLFG.hasEmbeddedChat = true

local type = type
local pairs = pairs
local pcall = pcall
local tostring = tostring
local tonumber = tonumber
local floor = math.floor
local format = string.format
local lower = string.lower
local gsub = string.gsub
local match = string.match
local insert = table.insert

ns.Const = ns.Const or {}
ns.State = ns.State or {}
ns.Fn = ns.Fn or {}
ns.Filters = ns.Filters or {}
ns.Listings = ns.Listings or {}
ns.Proximity = ns.Proximity or {}
ns.Zones = ns.Zones or {}
ns.Dungeons = ns.Dungeons or {}
ns.Requests = ns.Requests or {}
ns.GuildIgnore = ns.GuildIgnore or {}
ns.Shell = ns.Shell or {}
ns.Browse = ns.Browse or {}
ns.Options = ns.Options or {}

local Const = ns.Const
local State = ns.State
local Fn = ns.Fn

Const.ADDON = addonName
Const.TITLE = "Xius LFG"
Const.VERSION = "1.2.0"
Const.PREFIX = "|cffFFD100Xius LFG:|r "
Const.DEFAULT_INVITE = "inv for [activity], [level] [class] [role]"
Const.DEFAULT_RECRUIT = "[activity]? need [role]"
Const.DEFAULT_BLACKLIST_REASON = "Not inviting from this guild."
Const.DEFAULT_BLACKLIST_WHISPER = "Sorry, your guild <[guild]> is blacklisted: [reason]"

Const.DEFAULTS = {
    features = {
        detailsPanel = true,
        inviteWhisper = true,
        guildIgnoreReply = true,
    },
    detailsPanelInfoOnly = false,
    keepDetailsOpen = false,
    hideListingModifier = "CTRL",
    inviteTemplate = Const.DEFAULT_INVITE,
    recruitTemplate = Const.DEFAULT_RECRUIT,
    blacklistTemplate = Const.DEFAULT_BLACKLIST_WHISPER,
    ignoredGuilds = {},
}

Const.CHAR_DEFAULTS = {
    roles = {},
    openings = {},
    playerRoles = {},
    classFilters = {},
    playstyles = { [1] = true, [2] = true, [3] = true, [4] = true },
    minLevel = nil,
    maxLevel = nil,
    feedMode = "all",
    sidebarCollapsed = false,
    splitRatio = 0.50,
    listingSort = {
        all = {},
        group = {},
        player = {},
    },
    browseWidth = 1000,
    browseHeight = 600,
}

State.db = nil
State.char = nil
State.loaded = false
State.coreOk = false

---------------------------------------------------------------------------
-- Secret / readable guards
---------------------------------------------------------------------------

local secretSvc

local function GetSecretSvc()
    if secretSvc == nil then
        local core = _G.XiusCore or _G.XiusUI
        secretSvc = (type(core) == "table" and type(core.UseService) == "function" and core:UseService("SecretValue")) or false
    end
    return secretSvc or nil
end

function Fn.Hidden(value)
    local svc = GetSecretSvc()
    if svc then
        return svc:IsSecretTable(value)
    end
    local core = _G.XiusCore or _G.XiusUI
    if type(core) == "table" and type(core.Hidden) == "function" then
        local ok, hidden = pcall(core.Hidden, core, value)
        if ok then
            return hidden and true or false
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

function Fn.Num(value)
    local svc = GetSecretSvc()
    if svc then
        local v = Fn.Readable(value, "number")
        return v and svc:ReadableNumber(v) or nil
    end
    value = Fn.Readable(value, "number")
    if not value or value ~= value or value >= math.huge or value <= -math.huge then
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

function Fn.NormalizeName(name)
    name = Fn.Text(name)
    if not name then
        return nil
    end
    if _G.Ambiguate then
        local ok, short = pcall(_G.Ambiguate, name, "short")
        if ok and Fn.Text(short) then
            name = short
        end
    end
    if _G.RegionalUniqueNamesEnabled and _G.RegionalUniqueNamesEnabled() then
        name = string.gsub(name, "%-.+", "")
    end
    return name
end

function Fn.GuardBackdrop(frame)
    local core = _G.XiusCore or _G.XiusUI
    if type(core) == "table" and type(core.GuardBackdrop) == "function" then
        pcall(core.GuardBackdrop, core, frame)
    end
end

function Fn.InCombatLocked()
    if type(_G.InCombatLockdown) ~= "function" then
        return false
    end
    local ok, locked = pcall(_G.InCombatLockdown)
    if not ok or Fn.Hidden(locked) then
        return true
    end
    if _G.issecretvalue then
        local sok, secret = pcall(_G.issecretvalue, locked)
        if not sok or secret == true then
            return true
        end
    end
    return locked and true or false
end

function Fn.SafeCall(fn, ...)
    if type(fn) ~= "function" then
        return nil
    end
    local ok, a, b, c, d, e = pcall(fn, ...)
    if not ok then
        return nil
    end
    return Fn.Readable(a), Fn.Readable(b), Fn.Readable(c), Fn.Readable(d), Fn.Readable(e)
end

---------------------------------------------------------------------------
-- DB helpers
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

function Fn.OpenWhisper(target)
    target = Fn.Text(target)
    if not target then
        return false
    end
    if ns.Chat and ns.Chat.UI and type(ns.Chat.UI.OpenWhisper) == "function" then
        local ok, handled = pcall(ns.Chat.UI.OpenWhisper, target)
        if ok and handled then
            return true
        end
    end
    if type(_G.ChatFrame_SendTell) == "function" then
        pcall(_G.ChatFrame_SendTell, target)
        return true
    end
    return false
end

function Fn.GetChatUnreadCount()
    if ns.Chat and ns.Chat.Fn and ns.Chat.Fn.IsEnabled and ns.Chat.Fn.IsEnabled()
        and ns.Chat.History and type(ns.Chat.History.TotalUnread) == "function" then
        local ok, count = pcall(ns.Chat.History.TotalUnread)
        if ok then
            return Fn.Num(count) or 0
        end
    end
    return 0
end

function Fn.EnsureAccountDB()
    if type(_G.XiusLFGDB) ~= "table" then
        _G.XiusLFGDB = {}
    end
    local db = _G.XiusLFGDB
    if type(db.options) ~= "table" then
        db.options = {}
    end
    CopyDefaults(Const.DEFAULTS, db.options)
    if type(db.options.features) ~= "table" then
        db.options.features = {}
    end
    CopyDefaults(Const.DEFAULTS.features, db.options.features)
    State.db = db
    return db
end

function Fn.EnsureCharDB()
    if type(_G.XiusLFGCharDB) ~= "table" then
        _G.XiusLFGCharDB = {}
    end
    local db = _G.XiusLFGCharDB
    CopyDefaults(Const.CHAR_DEFAULTS, db)
    if type(db.listingSort) ~= "table" then
        db.listingSort = { all = {}, group = {}, player = {} }
    end
    State.char = db
    return db
end

function Fn.OptionsDB()
    local db = Fn.EnsureAccountDB()
    return db.options
end

function Fn.IsFeatureEnabled(key)
    local features = Fn.OptionsDB().features
    if type(features) ~= "table" then
        return true
    end
    return features[key] ~= false
end

function Fn.SetFeature(key, enabled)
    local features = Fn.OptionsDB().features
    features[key] = enabled and true or false
    if ns.Browse.OnOptionsChanged then
        ns.Browse.OnOptionsChanged("features")
    end
end

function Fn.Print(msg)
    if type(DEFAULT_CHAT_FRAME) == "table" and DEFAULT_CHAT_FRAME.AddMessage then
        DEFAULT_CHAT_FRAME:AddMessage(Const.PREFIX .. tostring(msg or ""))
    end
end

function Fn.CoreLoaded()
    if _G.XiusCore and _G.XiusCore.isCore then
        return true
    end
    if _G.XiusUI and _G.XiusUI.isCore then
        return true
    end
    local lib = _G.XiusCoreSettingsLib or _G.XiusUISettingsLib
    if lib then
        return true
    end
    return false
end

---------------------------------------------------------------------------
-- Module registration with XiusCore
---------------------------------------------------------------------------

function Fn.RegisterWithCore()
    if State.coreOk then
        return true
    end
    if not Fn.CoreLoaded() then
        return false
    end
    local core = _G.XiusCore or _G.XiusUI
    if type(core) == "table" and type(core.RegisterModule) == "function" then
        pcall(core.RegisterModule, core, "LFG", ns)
    end
    State.coreOk = true
    State.coreRegistered = true
    if ns.Options.Setup then
        ns.Options.Setup()
    end
    return true
end

function Fn.ApplyLive()
    if ns.Rides then ns.Rides.Sync() end
    if ns.Browse.Refresh then
        ns.Browse.Refresh()
    end
end

function Fn.ResetOptions()
    local db = Fn.EnsureAccountDB()
    local rides = db.options.rides
    db.options = { rides = rides }
    CopyDefaults(Const.DEFAULTS, db.options)
    Fn.ApplyLive()
end

function Fn.ResetWindowSize()
    local char = Fn.EnsureCharDB()
    char.browseWidth = nil
    char.browseHeight = nil
    if ns.Browse.ResetSize then
        ns.Browse.ResetSize()
    end
end

---------------------------------------------------------------------------
-- Slash
---------------------------------------------------------------------------

local function SlashHandler(msg)
    msg = lower(gsub(tostring(msg or ""), "^%s+", ""))
    if msg == "options" or msg == "config" or msg == "settings" then
        if ns.Options.Open then
            ns.Options.Open("features")
        end
        return
    end
    if msg == "whispers" then
        if ns.Chat and ns.Chat.UI and ns.Chat.UI.Toggle then
            ns.Chat.UI.Toggle()
        end
        return
    end
    if msg == "reset" then
        Fn.ResetWindowSize()
        Fn.Print("Browse window size reset.")
        return
    end
    if msg == "debug" then
        if ns.Browse.DebugStatus then
            ns.Browse.DebugStatus()
        end
        return
    end
    if ns.Browse.Toggle then
        ns.Browse.Toggle()
    else
        Fn.Print("Open Group Finder Browse to use Xius LFG.")
    end
end

SLASH_XIUSLFG1 = "/xlfg"
SLASH_XIUSLFG2 = "/xiuslfg"
SlashCmdList.XIUSLFG = SlashHandler

---------------------------------------------------------------------------
-- Load
---------------------------------------------------------------------------

local boot = CreateFrame("Frame")
boot:RegisterEvent("ADDON_LOADED")
boot:RegisterEvent("PLAYER_LOGIN")
boot:SetScript("OnEvent", function(self, event, name)
    if event == "ADDON_LOADED" then
        if name == addonName then
            Fn.EnsureAccountDB()
            Fn.EnsureCharDB()
            State.loaded = true
            Fn.RegisterWithCore()
            if ns.GuildIgnore.OnLoaded then
                ns.GuildIgnore.OnLoaded()
            end
            if ns.Browse.OnLoaded then
                ns.Browse.OnLoaded()
            end
            if ns.Chat and ns.Chat.OnLoaded then
                ns.Chat.OnLoaded()
            end
            if ns.Options.OnLoaded then
                ns.Options.OnLoaded()
            end
        elseif name == "XiusCore" then
            Fn.RegisterWithCore()
        end
    elseif event == "PLAYER_LOGIN" then
        Fn.RegisterWithCore()
        self:UnregisterEvent("PLAYER_LOGIN")
        if State.loaded then
            self:UnregisterEvent("ADDON_LOADED")
        end
        if ns.Browse.OnLogin then
            ns.Browse.OnLogin()
        end
        if ns.Chat and ns.Chat.OnLogin then
            ns.Chat.OnLogin()
        end
        self:UnregisterEvent("PLAYER_LOGIN")
    end
end)
