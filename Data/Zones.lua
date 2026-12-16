--[[
    Xius LFG — Classic zone graph for distance-to-instance sorting.
    Public map IDs and land borders only (no boats/portals/flight).
]]

local addonName, ns = ...
local Zones = ns.Zones
local Fn = ns.Fn
local pairs = pairs
local lower = string.lower
local gsub = string.gsub
local sort = table.sort

local AREA_IDS = {
    [1411] = 14, [1412] = 215, [1413] = 17, [1416] = 36, [1417] = 45,
    [1418] = 3, [1419] = 4, [1420] = 85, [1421] = 130, [1422] = 28,
    [1423] = 139, [1424] = 267, [1425] = 47, [1426] = 1, [1427] = 51,
    [1428] = 46, [1429] = 12, [1430] = 41, [1431] = 10, [1432] = 38,
    [1433] = 44, [1434] = 33, [1435] = 8, [1436] = 40, [1437] = 11,
    [1438] = 141, [1439] = 148, [1440] = 331, [1441] = 400, [1442] = 406,
    [1443] = 405, [1444] = 357, [1445] = 15, [1446] = 440, [1447] = 16,
    [1448] = 361, [1449] = 490, [1450] = 493, [1451] = 1377, [1452] = 618,
    [1453] = 1519, [1454] = 1637, [1455] = 1537, [1456] = 1638,
    [1457] = 1657, [1458] = 1497, [2482] = 616, [2521] = 16593,
    [2548] = 16591, [2652] = 16651,
}

local ZONE_NAMES = {
    [1411] = "Durotar", [1412] = "Mulgore", [1413] = "The Barrens",
    [1416] = "Alterac Mountains", [1417] = "Arathi Highlands", [1418] = "Badlands",
    [1419] = "Blasted Lands", [1420] = "Tirisfal Glades", [1421] = "Silverpine Forest",
    [1422] = "Western Plaguelands", [1423] = "Eastern Plaguelands", [1424] = "Hillsbrad Foothills",
    [1425] = "The Hinterlands", [1426] = "Dun Morogh", [1427] = "Searing Gorge",
    [1428] = "Burning Steppes", [1429] = "Elwynn Forest", [1430] = "Deadwind Pass",
    [1431] = "Duskwood", [1432] = "Loch Modan", [1433] = "Redridge Mountains",
    [1434] = "Stranglethorn Vale", [1435] = "Swamp of Sorrows", [1436] = "Westfall",
    [1437] = "Wetlands", [1438] = "Teldrassil", [1439] = "Darkshore",
    [1440] = "Ashenvale", [1441] = "Thousand Needles", [1442] = "Stonetalon Mountains",
    [1443] = "Desolace", [1444] = "Feralas", [1445] = "Dustwallow Marsh",
    [1446] = "Tanaris", [1447] = "Azshara", [1448] = "Felwood",
    [1449] = "Un'Goro Crater", [1450] = "Moonglade", [1451] = "Silithus",
    [1452] = "Winterspring", [1453] = "Stormwind City", [1454] = "Orgrimmar",
    [1455] = "Ironforge", [1456] = "Thunder Bluff", [1457] = "Darnassus",
    [1458] = "Undercity", [2482] = "Mount Hyjal", [2521] = "Zephras Isle",
    [2548] = "Riverglades", [2652] = "Shen'dralas",
}

local CONTINENT_IDS = {
    [1411] = 1, [1412] = 1, [1413] = 1,
    [1416] = 0, [1417] = 0, [1418] = 0, [1419] = 0, [1420] = 0,
    [1421] = 0, [1422] = 0, [1423] = 0, [1424] = 0, [1425] = 0,
    [1426] = 0, [1427] = 0, [1428] = 0, [1429] = 0, [1430] = 0,
    [1431] = 0, [1432] = 0, [1433] = 0, [1434] = 0, [1435] = 0,
    [1436] = 0, [1437] = 0,
    [1438] = 1, [1439] = 1, [1440] = 1, [1441] = 1, [1442] = 1,
    [1443] = 1, [1444] = 1, [1445] = 1, [1446] = 1, [1447] = 1,
    [1448] = 1, [1449] = 1, [1450] = 1, [1451] = 1, [1452] = 1,
    [1453] = 0, [1454] = 1, [1455] = 0, [1456] = 1, [1457] = 1, [1458] = 0,
    [2482] = 1, [2521] = 2991, [2548] = 0, [2652] = 1,
}

local BORDERS = {
    { 1413, 1440 }, { 1413, 1442 }, { 1413, 1412 }, { 1413, 1411 },
    { 1413, 1454 }, { 1413, 1445 }, { 1413, 1441 },
    { 1440, 1439 }, { 1440, 1448 }, { 1440, 1447 }, { 1440, 1442 },
    { 1442, 1443 }, { 1443, 1444 }, { 1444, 1441 }, { 1441, 1446 },
    { 1446, 1449 }, { 1449, 1451 }, { 1448, 1452 }, { 1448, 1450 },
    { 1450, 1452 }, { 1452, 2482 }, { 1443, 2652 },
    { 1420, 1421 }, { 1420, 1422 }, { 1421, 1424 }, { 1424, 1416 },
    { 1424, 1417 }, { 1424, 1425 }, { 1416, 1422 }, { 1422, 1423 },
    { 1422, 1425 }, { 1417, 1437 }, { 1437, 1432 }, { 1426, 1432 },
    { 1432, 1418 }, { 1432, 1427 }, { 1418, 1427 }, { 1427, 1428 },
    { 1428, 1433 }, { 1429, 1436 }, { 1429, 1431 }, { 1429, 1433 },
    { 1436, 1431 }, { 1431, 1430 }, { 1431, 1433 }, { 1431, 1434 },
    { 1430, 1435 }, { 1435, 1419 }, { 1418, 2548 }, { 1433, 2548 },
    { 1457, 1438 }, { 1454, 1411 }, { 1456, 1412 }, { 1453, 1429 },
    { 1455, 1426 }, { 1458, 1420 },
}

local graph, distances = {}, {}
for mapID in pairs(AREA_IDS) do
    graph[mapID] = {}
end
for i = 1, #BORDERS do
    local from, to = BORDERS[i][1], BORDERS[i][2]
    graph[from][#graph[from] + 1] = to
    graph[to][#graph[to] + 1] = from
end

local nameIndex
local function BuildNameIndex()
    if nameIndex then
        return
    end
    nameIndex = {}
    for id, name in pairs(ZONE_NAMES) do
        local key = Fn.Text(name)
        if key then
            key = lower(gsub(gsub(key, "[’‘]", "'"), "^the%s+", ""))
            key = gsub(key, "%s+", " ")
            nameIndex[key] = id
        end
    end
end

local function Known(id)
    id = Fn.Num(id)
    return id and AREA_IDS[id] and id or nil
end

function Zones.GetAreaID(uiMapID)
    uiMapID = Known(uiMapID)
    return uiMapID and AREA_IDS[uiMapID] or nil
end

function Zones.GetZoneName(zoneID)
    zoneID = Known(zoneID)
    return zoneID and ZONE_NAMES[zoneID] or nil
end

function Zones.GetContinentID(zoneID)
    zoneID = Known(zoneID)
    return zoneID and CONTINENT_IDS[zoneID] or nil
end

function Zones.GetZoneIDs()
    local ids = {}
    for id in pairs(AREA_IDS) do
        ids[#ids + 1] = id
    end
    table.sort(ids)
    return ids
end

function Zones.ResolveName(areaName)
    BuildNameIndex()
    local key = Fn.Text(areaName)
    if not key then
        return nil
    end
    key = lower(gsub(gsub(key, "[’‘]", "'"), "^the%s+", ""))
    key = gsub(key, "%s+", " ")
    return nameIndex[key]
end

function Zones.Distance(fromID, toID)
    local from, to = Known(fromID), Known(toID)
    if not from or not to then
        return nil
    end
    if from == to then
        return 0
    end
    local cached = distances[from] and distances[from][to]
    if cached ~= nil then
        return cached ~= false and cached or nil
    end
    local queue, visited = { from }, { [from] = 0 }
    local index = 1
    while index <= #queue and visited[to] == nil do
        local current = queue[index]
        index = index + 1
        local neighbors = graph[current]
        for n = 1, #neighbors do
            local neighbor = neighbors[n]
            if visited[neighbor] == nil then
                visited[neighbor] = visited[current] + 1
                queue[#queue + 1] = neighbor
            end
        end
    end
    local distance = visited[to]
    distances[from] = distances[from] or {}
    distances[to] = distances[to] or {}
    distances[from][to] = distance or false
    distances[to][from] = distance or false
    return distance
end
