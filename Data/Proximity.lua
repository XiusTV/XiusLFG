--[[
    Xius LFG — Distance from a player's reported area to activity entrances.
]]

local addonName, ns = ...
local Proximity = ns.Proximity
local Zones = ns.Zones
local Dungeons = ns.Dungeons
local Fn = ns.Fn

local type = type
local pairs = pairs
local ipairs = ipairs
local min = math.min
local huge = math.huge

local YELLOW_ZONE_STEPS = 3
local targets = {}

local function Normalize(value)
    value = Fn.Text(value)
    if not value then
        return nil
    end
    value = string.lower(string.gsub(string.gsub(value, "[’‘]", "'"), "^the%s+", ""))
    value = string.gsub(value, "%s+", " ")
    return value
end

local function Result(status, target, steps, maxSteps)
    local label
    if steps == 0 then
        label = "In same zone as dungeon"
    elseif steps then
        if maxSteps and maxSteps ~= steps then
            label = string.format("%d–%d zones away", steps, maxSteps)
        elseif steps == 1 then
            label = "1 zone away"
        else
            label = string.format("%d zones away", steps)
        end
    elseif status == "otherContinent" then
        label = "Different continent"
    else
        label = "Zone distance unknown"
    end
    return {
        status = status,
        label = label,
        activityName = target and target.activityName,
        zoneSteps = steps,
        maxZoneSteps = maxSteps,
    }
end

local function NamedTarget(name, label)
    local record = Dungeons.GetByName(name)
    if not record then
        return nil
    end
    local target = {
        activityName = label or name or record.name,
        instanceID = record.mapID,
        aliases = {},
        zones = {},
    }
    target.aliases[Normalize(record.name) or ""] = true
    for _, alias in ipairs(record.aliases) do
        local key = Normalize(alias)
        if key then
            target.aliases[key] = true
        end
    end
    for _, zoneID in ipairs(record.zones) do
        target.zones[zoneID] = true
    end
    return target
end

local function ResolveTarget(activityID, fallbackName)
    local cached = targets[activityID]
    if cached then
        return cached
    end
    local info
    if C_LFGList and C_LFGList.GetActivityInfoTable then
        info = Fn.Readable(Fn.SafeCall(C_LFGList.GetActivityInfoTable, activityID), "table")
    end
    if not info then
        return NamedTarget(fallbackName)
    end
    local category = Fn.Num(info.categoryID)
    if category and category ~= 2 and category ~= 3 and category ~= 114 then
        return nil
    end
    local fullName = Fn.Text(info.fullName)
    local shortName = Fn.Text(info.shortName)
    local label = fullName or shortName or fallbackName
    local target = NamedTarget(fullName, label) or NamedTarget(shortName, label) or NamedTarget(fallbackName, label)
    local mapID = Fn.Num(info.mapID)
    if not target and mapID and GetRealZoneText then
        target = NamedTarget(Fn.SafeCall(GetRealZoneText, mapID), label)
    end
    if not target and label then
        target = { activityName = label, aliases = {}, zones = {} }
        local key = Normalize(label)
        if key then
            target.aliases[key] = true
        end
    end
    if target then
        targets[activityID] = target
    end
    return target
end

local function Compare(sourceZones, target)
    local best, sameContinent, otherContinent
    if type(target) ~= "table" or type(target.zones) ~= "table" then
        return Result("unknown", target, nil)
    end
    for zoneID in pairs(sourceZones) do
        for entranceID in pairs(target.zones) do
            if entranceID == zoneID then
                return Result("near", target, 0)
            end
            local sourceContinent = Zones.GetContinentID(zoneID)
            local entranceContinent = Zones.GetContinentID(entranceID)
            if sourceContinent and entranceContinent then
                if sourceContinent == entranceContinent then
                    sameContinent = true
                    local steps = Zones.Distance(zoneID, entranceID)
                    if steps then
                        best = min(best or steps, steps)
                    end
                else
                    otherContinent = true
                end
            end
        end
    end
    if best then
        return Result(best <= YELLOW_ZONE_STEPS and "nearby" or "far", target, best)
    elseif sameContinent then
        return Result("unknown", target)
    elseif otherContinent then
        return Result("otherContinent", target)
    end
    return Result("unknown", target)
end

function Proximity.Get(areaName, activityIDs, activityNames)
    local area = Normalize(areaName)
    if not area then
        return Result("unknown")
    end
    local zoneID = Zones.ResolveName(areaName)
    local sourceZones
    local sourceInstanceID
    if not zoneID then
        local instance = Dungeons.GetByName(areaName)
        if instance then
            sourceZones = {}
            sourceInstanceID = instance.mapID
            for _, id in ipairs(instance.zones) do
                sourceZones[id] = true
            end
        end
    else
        sourceZones = { [zoneID] = true }
    end

    local candidates = {}
    activityIDs = Fn.Readable(activityIDs, "table")
    activityNames = Fn.Readable(activityNames, "table")
    if activityIDs and #activityIDs > 0 then
        for index, value in ipairs(activityIDs) do
            local id = Fn.Num(value)
            local fallback = activityNames and activityNames[index]
            local target = id and ResolveTarget(id, Fn.Text(fallback))
            if target then
                candidates[#candidates + 1] = target
            end
        end
    else
        for _, name in ipairs(activityNames or {}) do
            local target = NamedTarget(Fn.Text(name))
            if target then
                candidates[#candidates + 1] = target
            end
        end
    end
    if #candidates == 0 then
        return Result("unknown")
    end

    local best
    for _, target in ipairs(candidates) do
        if target.aliases[area] or (sourceInstanceID and sourceInstanceID == target.instanceID) then
            local result = Result("near", target, 0)
            result.atDungeon = true
            result.label = "In dungeon or at entrance"
            return result
        end
        if sourceZones then
            local candidate = Compare(sourceZones, target)
            if candidate and candidate.status == "near" then
                return candidate
            elseif candidate and (candidate.status == "nearby" or candidate.status == "far") then
                if not best or (candidate.zoneSteps or huge) < (best.zoneSteps or huge) then
                    best = candidate
                end
            elseif candidate and candidate.status == "otherContinent" and not best then
                best = candidate
            end
        end
    end
    return best or Result("unknown")
end

function Proximity.SortKey(entry)
    if not entry or entry.isDelisted then
        return nil
    end
    local area = entry.leader and entry.leader.areaName or entry.areaName
    if not area then
        return nil
    end
    local proximity = Proximity.Get(area, entry.activityIDs, entry.activities or { entry.activity })
    if not proximity then
        return nil
    end
    if proximity.status == "otherContinent" then
        return huge
    end
    local steps = proximity.zoneSteps
    if (proximity.status == "near" or proximity.status == "nearby" or proximity.status == "far")
        and type(steps) == "number" and steps >= 0 and steps < huge then
        return proximity.atDungeon == true and -1 or steps
    end
    return nil
end
