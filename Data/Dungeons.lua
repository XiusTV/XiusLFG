--[[
    Xius LFG — Instance entrance zones and aliases for proximity.
]]

local addonName, ns = ...
local Dungeons = ns.Dungeons
local Fn = ns.Fn

local pairs = pairs
local ipairs = ipairs
local lower = string.lower
local gsub = string.gsub

-- { mapID, name, entranceZoneIDs, aliases }
local DEFINITIONS = {
    { 33, "Shadowfang Keep", { 1421 }, { "SFK" } },
    { 34, "The Stockade", { 1453 }, { "The Stockades", "Stockade", "Stockades", "Stormwind Stockade" } },
    { 36, "The Deadmines", { 1436 }, { "Deadmines" } },
    { 43, "Wailing Caverns", { 1413 }, { "The Wailing Caverns", "WC" } },
    { 47, "Razorfen Kraul", { 1413 }, { "RFK" } },
    { 48, "Blackfathom Deeps", { 1440 }, { "The Blackfathom Deeps", "BFD" } },
    { 70, "Uldaman", { 1418 }, {} },
    { 90, "Gnomeregan", { 1426 }, { "Gnomer" } },
    { 109, "Sunken Temple", { 1435 }, { "The Sunken Temple", "Temple of Atal'Hakkar", "ST" } },
    { 129, "Razorfen Downs", { 1413 }, { "RFD" } },
    { 189, "Scarlet Monastery", { 1420 }, { "SM" } },
    { 209, "Zul'Farrak", { 1446 }, { "Zul Farrak", "ZF" } },
    { 229, "Blackrock Spire", { 1427, 1428 }, { "LBRS", "UBRS", "BRS" } },
    { 230, "Blackrock Depths", { 1427, 1428 }, { "BRD" } },
    { 249, "Onyxia's Lair", { 1445 }, { "Onyxia" } },
    { 289, "Scholomance", { 1422 }, { "Scholo" } },
    { 309, "Zul'Gurub", { 1434 }, { "Zul Gurub", "ZG" } },
    { 329, "Stratholme", { 1423 }, { "Strat" } },
    { 349, "Maraudon", { 1443 }, { "Mara" } },
    { 389, "Ragefire Chasm", { 1454 }, { "RFC" } },
    { 409, "Molten Core", { 1427, 1428 }, { "MC" } },
    { 429, "Dire Maul", { 1444 }, {} },
    { 469, "Blackwing Lair", { 1427, 1428 }, { "BWL" } },
    { 509, "Ruins of Ahn'Qiraj", { 1451 }, { "AQ20" } },
    { 531, "Temple of Ahn'Qiraj", { 1451 }, { "AQ40", "Ahn'Qiraj" } },
    { 533, "Naxxramas", { 1423 }, { "Naxx" } },
    { 3065, "Hall of Thanes", { 1455 }, { "The Hall of Thanes" } },
    { 2999, "Ruins of Lordaeron", { 1420 }, {} },
    { 2998, "Excavation Site", { 1437 }, {} },
    { 2959, "City of Dalaran", { 1416 }, { "Dalaran" } },
    { 2970, "The Drowned City", { 1434 }, { "Drowned City" } },
    { 3039, "Krol'dok Stronghold", { 2548 }, {} },
    { 2994, "Alcaz Prison", { 1445 }, {} },
    { 2974, "Blackmaw Hold", { 1447 }, {} },
    { 3001, "The Shaper's Terrace", { 1449 }, { "Shaper's Terrace" } },
    { 100001, "Hyjal Summit", { 2482 }, { "The Hyjal Summit" } },
    { 100002, "The Barrow Deeps", { 2482, 1452, 1447 }, { "Barrow Deeps" } },
}

local records, nameIndex = {}, {}

local function Normalize(value)
    value = Fn.Text(value)
    if not value then
        return nil
    end
    value = gsub(gsub(value, "[’‘]", "'"), "^%s+", "")
    value = gsub(gsub(value, "%s+$", ""), "%s+", " ")
    value = lower(gsub(value, "^the%s+", ""))
    return value ~= "" and value or nil
end

local function IndexAlias(key, record)
    if not key then
        return
    end
    local previous = nameIndex[key]
    if previous == nil or previous == record then
        nameIndex[key] = record
    else
        nameIndex[key] = false
    end
end

for _, def in ipairs(DEFINITIONS) do
    local record = {
        mapID = def[1],
        name = def[2],
        zones = def[3],
        aliases = def[4],
    }
    records[record.mapID] = record
    IndexAlias(Normalize(record.name), record)
    for _, alias in ipairs(record.aliases) do
        IndexAlias(Normalize(alias), record)
    end
end

function Dungeons.GetByMapID(mapID)
    mapID = Fn.Num(mapID)
    return mapID and records[mapID] or nil
end

function Dungeons.GetByName(name)
    local key = Normalize(name)
    if not key then
        return nil
    end
    local record = nameIndex[key]
    return record ~= false and record or nil
end

function Dungeons.All()
    return records
end
