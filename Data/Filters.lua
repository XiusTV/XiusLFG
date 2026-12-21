--[[
    Xius LFG — Listing parse, class/role/level/playstyle filters, hide listing.
]]

local addonName, ns = ...
local Filters = ns.Filters
local Fn = ns.Fn

local type = type
local pairs = pairs
local ipairs = ipairs
local next = next
local tonumber = tonumber
local floor = math.floor
local max = math.max
local insert = table.insert

local ROLES = {
    { key = "TANK", listingKey = "tank", tenPlayerLimit = 2, twentyPlayerLimit = 2 },
    { key = "HEALER", listingKey = "healer", tenPlayerLimit = 2, twentyPlayerLimit = 4 },
    { key = "DAMAGER", listingKey = "dps", tenPlayerLimit = 6, twentyPlayerLimit = 14 },
}

local PLAYSTYLES = {
    { id = 1, label = "Learning" },
    { id = 2, label = "Relaxed" },
    { id = 3, label = "Serious" },
    { id = 4, label = "Expert" },
}

local CLASS_ORDER = {
    "DRUID", "HUNTER", "MAGE", "PALADIN", "PRIEST", "ROGUE", "SHAMAN", "WARLOCK", "WARRIOR",
}

local hiddenListings = {}
local hiddenCounts = { [true] = 0, [false] = 0 }
local AGE_TOLERANCE = 2

Filters.ROLES = ROLES
Filters.PLAYSTYLES = PLAYSTYLES
Filters.CLASS_ORDER = CLASS_ORDER
Filters.Readable = Fn.Readable

local function ListingAge(info)
    local age = Fn.Num(info.age)
    if age and age >= 0 and age < math.huge then
        return age
    end
end

local function ReadPlaystyle(info)
    local playstyle = Fn.Num(info.generalPlaystyle)
    if playstyle and GetGeneralPlaystyleString then
        local name = Fn.Text(Fn.SafeCall(GetGeneralPlaystyleString, playstyle))
        if name then
            return name, playstyle
        end
    end
    return nil, playstyle
end

local function ReadMember(info, isGroup)
    info = Fn.Readable(info, "table")
    if not info then
        return nil
    end
    local roles = {}
    if isGroup == false then
        local advertised = Fn.Readable(info.lfgRoles, "table")
        if advertised then
            for _, role in ipairs(ROLES) do
                roles[role.key] = Fn.Readable(advertised[role.listingKey], "boolean") == true
            end
        end
    elseif isGroup then
        local assigned = Fn.Text(info.assignedRole)
        for _, role in ipairs(ROLES) do
            if assigned == role.key then
                roles[role.key] = true
                break
            end
        end
    end
    local areaName = Fn.Text(info.areaName)
    return {
        name = Fn.Text(info.name),
        class = Fn.Text(info.classFilename),
        className = Fn.Text(info.className),
        level = Fn.Num(info.level),
        areaName = areaName,
        isLeader = Fn.Readable(info.isLeader, "boolean") == true,
        roles = roles,
    }
end

function Filters.GetPlaystyles()
    for _, style in ipairs(PLAYSTYLES) do
        if GetGeneralPlaystyleString then
            local name = Fn.Text(Fn.SafeCall(GetGeneralPlaystyleString, style.id))
            if name then
                style.label = name
            end
        elseif _G["GROUP_FINDER_GENERAL_PLAYSTYLE" .. style.id] then
            local name = Fn.Text(_G["GROUP_FINDER_GENERAL_PLAYSTYLE" .. style.id])
            if name then
                style.label = name
            end
        end
    end
    return PLAYSTYLES
end

function Filters.NormalizePlaystyles(selection)
    selection = Fn.Readable(selection, "table")
    local normalized = {}
    for _, style in ipairs(PLAYSTYLES) do
        normalized[style.id] = not selection or selection[style.id] ~= false
    end
    return normalized
end

function Filters.AllPlaystylesSelected(selection)
    selection = Fn.Readable(selection, "table")
    if not selection then
        return true
    end
    for _, style in ipairs(PLAYSTYLES) do
        if selection[style.id] ~= true then
            return false
        end
    end
    return true
end

function Filters.IsPlaystyleSelected(selection, id)
    id = Fn.Num(id)
    if not id then
        return false
    end
    selection = Fn.Readable(selection, "table")
    return not selection or selection[id] == true
end

function Filters.ReadListing(resultID, info)
    resultID = Fn.Num(resultID)
    if not resultID or not C_LFGList then
        return nil
    end
    info = Fn.Readable(info, "table") or Fn.Readable(Fn.SafeCall(C_LFGList.GetSearchResultInfo, resultID), "table")
    if not info then
        return nil
    end

    local listing = {
        id = resultID,
        name = Fn.Text(info.leaderName),
        partyGUID = Fn.Text(info.partyGUID),
        age = ListingAge(info),
        numMembers = Fn.Num(info.numMembers),
        title = Fn.Text(info.name),
        comment = Fn.Text(info.comment),
        isDelisted = Fn.Readable(info.isDelisted, "boolean") == true,
        hasSelf = Fn.Readable(info.hasSelf, "boolean") == true,
        newPlayerFriendly = Fn.Readable(info.newPlayerFriendly, "boolean") == true,
        activityIDs = {},
        members = {},
        roleCounts = {},
        openings = {},
    }
    listing.playstyle, listing.playstyleID = ReadPlaystyle(info)
    listing._nativeCacheSafe = Fn.Num(info.searchResultID) == resultID and listing.name ~= nil

    local activities = Fn.Readable(info.activityIDs, "table")
    if not activities or #activities == 0 then
        listing._nativeCacheSafe = false
    end
    if activities then
        for _, activityID in ipairs(activities) do
            activityID = Fn.Num(activityID)
            if activityID then
                insert(listing.activityIDs, activityID)
            else
                listing._nativeCacheSafe = false
            end
        end
    end

    if not listing.numMembers or listing.numMembers < 1 then
        return listing
    end

    listing.isGroup = listing.numMembers > 1
    for index = 1, listing.numMembers do
        local member
        if C_LFGList.GetSearchResultPlayerInfo then
            member = ReadMember(Fn.SafeCall(C_LFGList.GetSearchResultPlayerInfo, resultID, index), listing.isGroup)
        end
        if member then
            insert(listing.members, member)
            if member.isLeader or (listing.name and member.name == listing.name) then
                listing.leader = member
            end
        else
            listing._nativeCacheSafe = false
        end
    end

    if listing.isGroup == false then
        listing.leader = listing.members[1]
    end
    if not listing.leader and C_LFGList.GetSearchResultLeaderInfo then
        listing.leader = ReadMember(Fn.SafeCall(C_LFGList.GetSearchResultLeaderInfo, resultID), listing.isGroup)
        if listing.leader then
            listing.fallbackLeader = listing.leader
            insert(listing.members, listing.leader)
        end
    end
    if not listing.leader or not listing.leader.name then
        listing._nativeCacheSafe = false
    end

    listing.areaName = listing.leader and listing.leader.areaName
    if listing.isGroup == false and listing.leader then
        listing.roles = listing.leader.roles
        listing.class = listing.leader.class
        listing.level = listing.leader.level
    end

    if listing.isGroup and C_LFGList.GetSearchResultMemberCounts then
        local counts = Fn.Readable(Fn.SafeCall(C_LFGList.GetSearchResultMemberCounts, resultID), "table")
        if counts then
            for _, role in ipairs(ROLES) do
                local key = role.key
                listing.roleCounts[key] = Fn.Num(counts[key])
                local remaining = Fn.Num(counts[key .. "_REMAINING"])
                if remaining then
                    listing.openings[key] = max(0, remaining)
                end
            end
        end
    end

    return listing
end

function Filters.NormalizeLevels(minLevel, maxLevel)
    local minimum = tonumber(minLevel)
    local maximum = tonumber(maxLevel)
    if minimum then
        minimum = floor(minimum)
    end
    if maximum then
        maximum = floor(maximum)
    end
    if minimum and maximum and minimum > maximum then
        return maximum, minimum
    end
    return minimum, maximum
end

local function AnySelected(selection)
    for _, selected in pairs(selection or {}) do
        if selected == true then
            return true
        end
    end
    return false
end

local function MatchesPlaystyle(listing, selection, allSelected)
    if allSelected then
        return true
    end
    local id = Fn.Num(listing.playstyleID)
    if id then
        return Filters.IsPlaystyleSelected(selection, id)
    end
    local name = Fn.Text(listing.playstyle)
    if name then
        for _, style in ipairs(Filters.GetPlaystyles()) do
            if name == style.label then
                return Filters.IsPlaystyleSelected(selection, style.id)
            end
        end
    end
    return false
end

local function OffersSelectedRole(roles, selectedRoles)
    for _, role in ipairs(ROLES) do
        if selectedRoles[role.key] == true and roles and roles[role.key] == true then
            return true
        end
    end
    return false
end

local function GroupHasRole(listing, key)
    if listing.roleCounts and (listing.roleCounts[key] or 0) > 0 then
        return true
    end
    for _, member in ipairs(listing.members or {}) do
        if member.roles and member.roles[key] == true then
            return true
        end
    end
    return false
end

local function GroupHasSelectedRoles(listing, selectedRoles)
    local matched = false
    for _, role in ipairs(ROLES) do
        if selectedRoles[role.key] == true then
            if not GroupHasRole(listing, role.key) then
                return false
            end
            matched = true
        end
    end
    return matched
end

local function GroupMatchesClasses(listing, selectedClasses)
    local present = {}
    for _, member in ipairs(listing.members or {}) do
        if member.class and member.class ~= "" then
            present[member.class] = true
        end
    end
    for class, selected in pairs(selectedClasses) do
        if selected == true and not present[class] then
            return false
        end
        if selected == false and present[class] then
            return false
        end
    end
    return true
end

local function PlayerMatchesClasses(class, selectedClasses, hasIncluded)
    if class and class ~= "" then
        local selected = selectedClasses[class]
        return selected == true or (selected ~= false and not hasIncluded)
    end
    for _, selected in pairs(selectedClasses) do
        if type(selected) == "boolean" then
            return false
        end
    end
    return true
end

local function MemberMatches(member, filterRoles, selectedRoles, minimum, maximum)
    if filterRoles and not OffersSelectedRole(member.roles, selectedRoles) then
        return false
    end
    if (minimum or maximum) and not member.level then
        return false
    end
    return (not minimum or member.level >= minimum) and (not maximum or member.level <= maximum)
end

function Filters.Prepare(settings)
    local minimum, maximum = Filters.NormalizeLevels(settings.minLevel, settings.maxLevel)
    return {
        minimum = minimum,
        maximum = maximum,
        groupRoles = AnySelected(settings.roles),
        playerRoles = AnySelected(settings.playerRoles),
        includedClasses = AnySelected(settings.classFilters),
        allPlaystyles = Filters.AllPlaystylesSelected(settings.playstyles),
    }
end

function Filters.Matches(listing, settings, prepared)
    if not listing then
        return false
    end
    if ns.GuildIgnore and ns.GuildIgnore.MatchListing and ns.GuildIgnore.MatchListing(listing) then
        return false
    end
    if not settings then
        return true
    end
    if not MatchesPlaystyle(listing, settings.playstyles, prepared and prepared.allPlaystyles) then
        return false
    end
    if listing.isGroup then
        for _, role in ipairs(ROLES) do
            local key = role.key
            if settings.openings and settings.openings[key] == true then
                if not listing.openings or (listing.openings[key] or 0) <= 0 then
                    return false
                end
            end
        end
    end

    local classFilters = settings.classFilters
    if classFilters and next(classFilters) then
        if listing.isGroup then
            if not GroupMatchesClasses(listing, classFilters) then
                return false
            end
        elseif not PlayerMatchesClasses(listing.class, classFilters, prepared and prepared.includedClasses) then
            return false
        end
    end

    local selectedRoles = listing.isGroup == false and settings.playerRoles or settings.roles
    local filterRoles, minimum, maximum
    if prepared then
        filterRoles = listing.isGroup == false and prepared.playerRoles or prepared.groupRoles
        minimum, maximum = prepared.minimum, prepared.maximum
    else
        filterRoles = AnySelected(selectedRoles)
        minimum, maximum = Filters.NormalizeLevels(settings.minLevel, settings.maxLevel)
    end
    if not filterRoles and not minimum and not maximum then
        return true
    end

    if listing.isGroup == false then
        return MemberMatches(listing, filterRoles, selectedRoles, minimum, maximum)
    end
    if not listing.isGroup then
        return false
    end
    if filterRoles and not GroupHasSelectedRoles(listing, settings.roles) then
        return false
    end
    if not minimum and not maximum then
        return true
    end
    for _, member in ipairs(listing.members or {}) do
        if MemberMatches(member, filterRoles, selectedRoles, minimum, maximum) then
            return true
        end
    end
    return false
end

function Filters.GetListingNote(entry)
    entry = Fn.Readable(entry, "table")
    if not entry then
        return nil
    end
    local text = Fn.Text(entry.listingComment) or Fn.Text(entry.comment)
    if text then
        return text
    end
    if entry.isWhisper and entry.groupListing then
        return Filters.GetListingNote(entry.groupListing)
    end
end

function Filters.CanHideListing(entry)
    entry = Fn.Readable(entry, "table")
    if not entry then
        return false
    end
    return entry.partyGUID ~= nil
        and entry.id ~= nil
        and entry.age ~= nil
        and entry.isGroup ~= nil
        and entry.isDelisted ~= true
        and entry.hasSelf ~= true
        and entry.isWhisper ~= true
end

function Filters.HideListing(entry)
    if not Filters.CanHideListing(entry) then
        return false
    end
    local previous = hiddenListings[entry.partyGUID]
    if not previous or previous.isGroup ~= entry.isGroup then
        if previous then
            hiddenCounts[previous.isGroup] = hiddenCounts[previous.isGroup] - 1
        end
        hiddenCounts[entry.isGroup] = (hiddenCounts[entry.isGroup] or 0) + 1
    end
    hiddenListings[entry.partyGUID] = { isGroup = entry.isGroup, age = entry.age }
    return true
end

function Filters.IsListingHidden(entry)
    if not entry or entry.isWhisper or entry.hasSelf then
        return false
    end
    local hidden = entry.partyGUID and hiddenListings[entry.partyGUID]
    return hidden ~= nil and hidden.isGroup == entry.isGroup
end

function Filters.ClearHiddenListings()
    hiddenListings = {}
    hiddenCounts = { [true] = 0, [false] = 0 }
end

function Filters.GetHiddenListingCount()
    return (hiddenCounts[true] or 0) + (hiddenCounts[false] or 0)
end

function Filters.IsHideListingClick(button)
    if button ~= "LeftButton" then
        return false
    end
    local mod = Fn.OptionsDB().hideListingModifier
    if mod == "NONE" or not mod then
        return false
    end
    if IsShiftKeyDown and IsShiftKeyDown() then
        return false
    end
    if mod == "CTRL" then
        return IsControlKeyDown and IsControlKeyDown()
    end
    if mod == "ALT" then
        return IsAltKeyDown and IsAltKeyDown()
    end
    return false
end

function Filters.RoleSortIndex(roles)
    if not roles then
        return 4
    end
    if roles.TANK then
        return 1
    end
    if roles.HEALER then
        return 2
    end
    if roles.DAMAGER then
        return 3
    end
    return 4
end
