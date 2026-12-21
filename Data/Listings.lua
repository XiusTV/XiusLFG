--[[
    Xius LFG — Search result collection and browse decoration.
]]

local addonName, ns = ...
local Listings = ns.Listings
local Filters = ns.Filters
local Fn = ns.Fn

local type = type
local pairs = pairs
local ipairs = ipairs
local insert = table.insert
local huge = math.huge

local activityCache = {}
local nativeReads = {
    entries = {},
    dirty = {},
    batch = nil,
    delistedTimes = {},
    delistedBatch = nil,
    delistedGeneration = 0,
}

---------------------------------------------------------------------------
-- Activity names and raid size hints
---------------------------------------------------------------------------

local function ReadActivityMeta(activityID)
    activityID = Fn.Num(activityID)
    if not activityID or not C_LFGList then
        return nil
    end
    local cached = activityCache[activityID]
    if cached then
        return cached
    end
    local info = Fn.Readable(Fn.SafeCall(C_LFGList.GetActivityInfoTable, activityID), "table")
    local shortName = info and Fn.Text(info.shortName)
    local fullName = info and Fn.Text(info.fullName)
    local name = shortName or fullName
    local size = info and Fn.Num(info.maxNumPlayers)
    local category = info and Fn.Num(info.categoryID)
    local capacity
    if size and size > 0 and size < huge and size % 1 == 0 and (category == 2 or category == 114) then
        capacity = size
    end
    cached = {
        name = name or false,
        capacity = capacity,
    }
    activityCache[activityID] = cached
    return cached
end

function Listings.ActivityName(activityID)
    local meta = ReadActivityMeta(activityID)
    return meta and meta.name or nil
end

function Listings.ActivityNames(entry, batchCache)
    entry = Fn.Readable(entry, "table")
    if not entry then
        return {}
    end
    batchCache = batchCache or {}
    local names = {}
    local capacity, knownCapacity = 0, #(entry.activityIDs or {}) > 0
    for _, id in ipairs(entry.activityIDs or {}) do
        id = Fn.Num(id)
        if id then
            if batchCache[id] == nil then
                batchCache[id] = ReadActivityMeta(id)
            end
            local meta = batchCache[id]
            if meta and meta.name then
                insert(names, meta.name)
            end
            if meta and meta.capacity then
                capacity = math.max(capacity, meta.capacity)
            else
                knownCapacity = false
            end
        else
            knownCapacity = false
        end
    end
    if entry.isGroup then
        entry.tenPlayerActivity = knownCapacity and capacity == 10 or nil
        entry.twentyPlayerActivity = knownCapacity and capacity == 20 or nil
    end
    return names
end

function Listings.Decorate(entry, batchCache)
    entry = Fn.Readable(entry, "table")
    if not entry or entry.isGroup == nil then
        return nil
    end
    batchCache = batchCache or {}
    entry.activities = Listings.ActivityNames(entry, batchCache)
    entry.activity = entry.activities[1]
    local level = entry.leader and entry.leader.level or entry.level
    entry.level = level and level > 0 and level or nil
    if entry.isGroup then
        local count = Fn.Num(entry.numMembers)
        entry.memberCount = count and count >= 1 and count < huge and count % 1 == 0 and count or nil
    else
        entry.memberCount = nil
        entry.role = Filters.RoleSortIndex(entry.roles)
    end
    return entry
end

---------------------------------------------------------------------------
-- Native batch reads
---------------------------------------------------------------------------

local function SameListingContact(left, right)
    if not left or not right then
        return false
    end
    if left.partyGUID and right.partyGUID then
        return left.partyGUID == right.partyGUID
    end
    if left.name and right.name then
        return left.name == right.name and left.isGroup == right.isGroup
    end
    return left.id ~= nil and left.id == right.id
end

local function DelistedCopy(entry)
    if entry.isDelisted then
        return entry
    end
    local timing = nativeReads.delistedTimes[entry.id]
    if not timing or not SameListingContact(timing, entry) then
        timing = {
            name = entry.name,
            partyGUID = entry.partyGUID,
            isGroup = entry.isGroup,
            at = GetTime and GetTime() or 0,
        }
        nativeReads.delistedTimes[entry.id] = timing
    end
    local copy = {}
    for key, value in pairs(entry) do
        copy[key] = value
    end
    copy.isDelisted = true
    copy._delistedAt = timing.at
    return copy
end

function Listings.Invalidate(resultID)
    resultID = Fn.Num(resultID)
    if resultID then
        nativeReads.dirty[resultID] = true
    else
        nativeReads.entries = {}
        nativeReads.dirty = {}
    end
end

function Listings.InvalidateAll()
    Listings.Invalidate(nil)
    nativeReads.batch = nil
end

local function ReadResultList(fn)
    if type(fn) ~= "function" then
        return nil
    end
    local a, b = Fn.SafeCall(fn)
    local tbl = Fn.Readable(b, "table") or Fn.Readable(a, "table")
    if tbl and #tbl > 0 then
        return tbl
    end
    return nil
end

local function ResultIDs(hostResults)
    if type(hostResults) == "table" and #hostResults > 0 then
        return hostResults
    end
    if C_LFGList then
        local filtered = ReadResultList(C_LFGList.GetFilteredSearchResults)
        if filtered then
            return filtered
        end
        local raw = ReadResultList(C_LFGList.GetSearchResults)
        if raw then
            return raw
        end
    end
    if type(hostResults) == "table" then
        return hostResults
    end
    return {}
end

function Listings.CollectSearchResults(hostResults)
    if not C_LFGList then
        return {}, 0
    end
    local batch = Fn.Readable(hostResults, "table")
    local results = ResultIDs(batch)
    local clockBatch = batch or results
    if nativeReads.delistedBatch ~= clockBatch then
        nativeReads.delistedTimes = {}
        nativeReads.delistedBatch = clockBatch
    end
    local generation = (nativeReads.delistedGeneration or 0) + 1
    nativeReads.delistedGeneration = generation

    local matches = {}
    local current = {}
    local batchCache = {}
    local order = 0

    for _, rawID in ipairs(results) do
        local id = Fn.Num(rawID)
        if id and (id <= 0 or id >= huge or id % 1 ~= 0) then
            id = nil
        end
        if id then
            local previous = nativeReads.entries[id]
            local cached = previous and not nativeReads.dirty[id] and previous
            local entry = cached
            if not entry and previous and previous.isDelisted then
                local info = Fn.Readable(Fn.SafeCall(C_LFGList.GetSearchResultInfo, id), "table")
                if info then
                    local guid = Fn.Text(info.partyGUID)
                    local same = guid and previous.partyGUID and guid == previous.partyGUID
                        or not guid and Fn.Text(info.leaderName) == previous.name
                    if same and Fn.Num(info.searchResultID) == id
                        and Fn.Readable(info.isDelisted, "boolean") == true then
                        entry, cached = previous, previous
                    else
                        entry = Filters.ReadListing(id, info)
                    end
                end
            elseif not entry then
                entry = Filters.ReadListing(id)
            end
            if not cached and entry and entry.isDelisted and previous
                and (SameListingContact(previous, entry)
                    or entry.partyGUID and entry.partyGUID == previous.partyGUID) then
                entry = DelistedCopy(previous)
                if entry == previous then
                    cached = entry
                end
            end
            local timing = nativeReads.delistedTimes[id]
            if timing then
                if entry and (not entry.isDelisted or not SameListingContact(timing, entry)) then
                    nativeReads.delistedTimes[id] = nil
                else
                    timing.generation = generation
                    if entry and not cached then
                        entry._delistedAt = timing.at
                    end
                end
            end
            if entry and entry.isGroup ~= nil then
                if not cached then
                    Listings.Decorate(entry, batchCache)
                end
                order = order + 1
                entry.order = order
                insert(matches, entry)
                if entry._nativeCacheSafe == true then
                    current[id] = entry
                end
            end
        end
    end

    for id, timing in pairs(nativeReads.delistedTimes) do
        if timing.generation ~= generation then
            nativeReads.delistedTimes[id] = nil
        end
    end

    nativeReads.entries = current
    nativeReads.dirty = {}
    nativeReads.batch = batch or results

    return matches, #results
end