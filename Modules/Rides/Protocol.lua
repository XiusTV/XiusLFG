local _, ns = ...

local Rides = ns.Rides or {}
ns.Rides = Rides
local Wire = {}
Rides.Wire = Wire

Wire.networks = {
    WUBER = { title = "Wuber / Open Market", root = "Wuber", legacy = "WuberNet" },
    WYFT = { title = "Wyft", root = "Wyft", legacy = "WyftNet" },
}

Wire.EATS_PROTO = "e1"
Wire.EATS_DEFAULT_FEE = 5000
Wire.EATS_MAX_STACKS = 6
Wire.EATS_STACK_SIZE = 20
Wire.EATS_MAX_BYTES = 80

Wire.EATS_WATER = { 5350, 2288, 2136, 3772, 8077, 8078, 8079 }
Wire.EATS_FOOD = { 5349, 1113, 1114, 1487, 8075, 8076, 22895 }
Wire.EATS_WATER_SPELLS = { 5504, 5505, 5506, 6127, 10138, 10139, 10140 }
Wire.EATS_FOOD_SPELLS = { 587, 597, 990, 6129, 10144, 10145, 28612 }
Wire.EATS_MIN_LEVEL = { 1, 5, 15, 25, 35, 45, 55 }
Wire.EATS_WATER_NAMES = {
    "Conjured Water (R1)", "Conjured Fresh Water (R2)", "Conjured Purified Water (R3)",
    "Conjured Spring Water (R4)", "Conjured Mineral Water (R5)", "Conjured Sparkling Water (R6)",
    "Conjured Crystal Water (R7)",
}
Wire.EATS_FOOD_NAMES = {
    "Conjured Muffin (R1)", "Conjured Bread (R2)", "Conjured Rye (R3)",
    "Conjured Pumpernickel (R4)", "Conjured Sourdough (R5)", "Conjured Sweet Roll (R6)",
    "Conjured Cinnamon Roll (R7)",
}
Wire.EATS_ITEMS = {}
for r = 1, 7 do
    Wire.EATS_ITEMS[Wire.EATS_WATER[r]] = { kind = "water", rank = r, minLevel = Wire.EATS_MIN_LEVEL[r] }
    Wire.EATS_ITEMS[Wire.EATS_FOOD[r]] = { kind = "food", rank = r, minLevel = Wire.EATS_MIN_LEVEL[r] }
end

Wire.PORTAL_CITIES = {
    Alliance = { "Stormwind", "Ironforge", "Darnassus" },
    Horde = { "Orgrimmar", "Undercity", "Thunder Bluff" },
    Neutral = { "Stormwind", "Ironforge", "Darnassus", "Orgrimmar", "Undercity", "Thunder Bluff" },
}

local known = {}
for kind in ("D X Q R A N C S T P K B F G V W L Y J U VG H M Z I E O"):gmatch("%S+") do
    known[kind] = true
end

function Wire.Hidden(value)
    return issecretvalue and issecretvalue(value) or false
end

function Wire.Text(value)
    if not Wire.Hidden(value) and type(value) == "string" then return value end
end

local function field(value, limit)
    if Wire.Hidden(value) then return nil end
    if type(value) == "boolean" then return value and "1" or "0" end
    if type(value) == "number" then
        if value ~= value then return nil end
        return tostring(math.min(999999999, math.max(0, math.floor(value))))
    end
    local text = (type(value) == "string" and value or ""):gsub("|", ""):gsub("[%s~]+", " ")
    text = text:match("^ *(.-) *$") or ""
    local cut = math.min(limit, #text)
    while cut > 0 do
        local byte = text:byte(cut + 1)
        if not byte or byte < 128 or byte >= 192 then break end
        cut = cut - 1
    end
    return text:sub(1, cut)
end

function Wire.Encode(kind, ...)
    if not known[Wire.Text(kind)] then return nil end
    local limit = 60
    repeat
        local fields = {kind, "1"}
        for i = 1, select("#", ...) do
            local text = field((select(i, ...)), limit)
            if text == nil then return nil end
            fields[#fields + 1] = text
        end
        local message = table.concat(fields, "~")
        if #message <= 255 then return message end
        if limit == 0 then return nil end
        limit = math.max(0, limit - 8)
    until false
end

function Wire.Decode(text)
    text = Wire.Text(text)
    if not text or #text > 255 or text:find("[%z\1-\31|]") then return nil end
    local kind, version, first = text:match("^([A-Z]+)~(%d+)()")
    if not known[kind] or tonumber(version) ~= 1 then return nil end
    local fields = {}
    if first <= #text then
        if text:sub(first, first) ~= "~" then return nil end
        for value in (text:sub(first + 1) .. "~"):gmatch("(.-)~") do
            fields[#fields + 1] = value
        end
    end
    return kind, fields
end

function Wire.Number(value, maximum)
    if Wire.Hidden(value) then return nil end
    if type(value) == "string" and not value:match("^%d+$") then return nil end
    if type(value) ~= "string" and type(value) ~= "number" then return nil end
    local n = tonumber(value)
    if n and n >= 0 and n <= maximum and n == math.floor(n) then return n end
end

function Wire.FormatFare(value)
    local copper = Wire.Number(value, 99999999)
    if not copper then return nil end
    if copper == 0 then return "0c" end
    local gold = math.floor(copper / 10000)
    local silver = math.floor(copper % 10000 / 100)
    local rest = copper % 100
    return (gold > 0 and gold .. "g" or "")
        .. (silver > 0 and silver .. "s" or "")
        .. (rest > 0 and rest .. "c" or "")
end

function Wire.ParseFare(value)
    value = Wire.Text(value)
    if not value then return nil end
    value = value:lower():match("^%s*(.-)%s*$")
    if value:match("^%d+$") then return Wire.Number(value, 99999999) end
    local total, seen, pos = 0, {}, 1
    while pos <= #value do
        local amount, unit, nextPos = value:match("^(%d+)%s*([gsc])%s*()", pos)
        if not amount or seen[unit] then return nil end
        seen[unit] = true
        total = total + tonumber(amount) * (unit == "g" and 10000 or unit == "s" and 100 or 1)
        if total > 99999999 then return nil end
        pos = nextPos
    end
    if pos == 1 then return nil end
    return total
end

function Wire.ID(value)
    value = Wire.Text(value)
    return value and #value == 6 and value:match("^[A-Za-z]+$") and value or nil
end

function Wire.OrderID(value)
    value = Wire.Text(value)
    return value and #value == 6 and value:match("^[A-Za-z0-9]+$") and value or nil
end

function Wire.ServiceType(service)
    local text = Wire.Text(service)
    if not text or text == "" then return "SUMMON" end
    local low = text:lower()
    if low:find("portal", 1, true) and not low:find("summon", 1, true) then
        return "PORTAL"
    end
    return "SUMMON"
end

function Wire.IsRealmTail(tail)
    tail = Wire.Text(tail)
    if not tail or tail == "" then return false end
    local low = tail:lower()
    if low:find("%d") or low:match("^camwow") then return true end
    local realm = Wire.Text(GetRealmName and GetRealmName())
    if realm and realm ~= "" then
        local normRealm = realm:lower():gsub("[%s%-]", "")
        local normTail = low:gsub("[%s%-]", "")
        if normTail == normRealm then return true end
    end
    return false
end

function Wire.Peer(value)
    value = Wire.Text(value)
    if not value or #value > 80 or value:find("[%z\1-\31|~]") then return nil end
    local raw = value:match("^%s*(.-)%s*$")
    if raw == "" or raw:find("[^%w%-%s'%128-\255]") then return nil end
    local stripped = raw
    local head, tail = raw:match("^(.-)%-([^%-]+)$")
    if head and head ~= "" and tail and Wire.IsRealmTail(tail) then
        stripped = head
    end
    local key = stripped:lower():gsub("[%s%-]+", " "):match("^%s*(.-)%s*$")
    if not key or key == "" then return nil end
    local peer = raw:gsub("%s*%-%s*", "-"):gsub("%s+", "-")
    return peer, key
end

local channelWords = {ride=true, lift=true, road=true, trip=true, fare=true, route=true,
    wheel=true, lane=true, mile=true, path=true, hop=true, way=true, stop=true}

function Wire.Channel(prefix, name)
    local network = Wire.networks[prefix]
    name = Wire.Text(name)
    if not network or not name then return false end
    name = name:lower()
    if name == network.legacy:lower() then return true end
    local word = name:match("^" .. network.root:lower() .. "(%a+)[ahx]%d*$")
    return word and channelWords[word] == true or false
end

function Wire.Beacon(fields)
    if fields[7] == "paused" then
        return { paused = true }
    end
    local price = Wire.Number(fields[5], 99999999)
    if not price or not fields[1] or fields[1] == "" then return nil end
    if fields[7] ~= "open" and fields[7] ~= "busy" then return nil end
    local real = Wire.Number(fields[36], 4999)
    if price == 5000 and real then price = real end
    local x, y = Wire.Number(fields[3], 1000), Wire.Number(fields[4], 1000)
    return {
        destination = fields[1], fare = price, service = fields[6],
        serviceType = Wire.ServiceType(fields[6]),
        state = fields[7], faction = fields[10], map = Wire.Number(fields[2], 999999),
        x = x and x / 1000, y = y and y / 1000, seats = Wire.Number(fields[9], 40),
    }
end

local function parseStock(value)
    value = Wire.Text(value)
    if value == "r" then return "r" end
    return Wire.Number(value, 999)
end

function Wire.EatsBeacon(fields)
    if Wire.Text(fields[1]) ~= Wire.EATS_PROTO then return nil end
    local mode = Wire.Text(fields[2])
    local side = Wire.Text(fields[3])
    if side ~= "A" and side ~= "H" then return nil end
    if mode == "a" then
        return { ask = true, faction = side }
    end
    if mode == "0" then
        return { paused = true, faction = side }
    end
    if mode ~= "1" then return nil end
    local water = parseStock(fields[4])
    local food = parseStock(fields[5])
    local fee = Wire.Number(fields[6], 99999999)
    local map = Wire.Number(fields[7], 99999)
    local rank = Wire.Number(fields[8], 6)
    if water == nil or food == nil or not fee or fee < 1 or map == nil or rank == nil then
        return nil
    end
    local maxWater, maxFood
    local maxWF = Wire.Text(fields[9])
    if maxWF and maxWF ~= "" then
        local mw, mf = maxWF:match("^([0-7])([0-7])$")
        if not mw then return nil end
        maxWater, maxFood = tonumber(mw), tonumber(mf)
    end
    local readyWater = fields[10] and fields[10] ~= "" and Wire.Number(fields[10], 127) or nil
    local readyFood = fields[11] and fields[11] ~= "" and Wire.Number(fields[11], 127) or nil
    local claim = Wire.Text(fields[12])
    if claim == "" or claim == "-" then claim = nil end
    return {
        serviceType = "EATS",
        faction = side,
        water = water,
        food = food,
        fare = fee,
        map = map > 0 and map or nil,
        rank = rank,
        maxWater = maxWater,
        maxFood = maxFood,
        readyWater = readyWater,
        readyFood = readyFood,
        claim = claim,
    }
end

function Wire.EncodeEatsAsk(side)
    side = Wire.Text(side)
    if side ~= "A" and side ~= "H" then return nil end
    return Wire.Encode("E", Wire.EATS_PROTO, "a", side)
end

function Wire.EncodeEatsBeacon(on, side, water, food, fee, map, rank, maxWater, maxFood, readyW, readyF, claim)
    side = Wire.Text(side)
    if side ~= "A" and side ~= "H" then return nil end
    fee = Wire.Number(fee, 99999999)
    if not fee or fee < 1 then return nil end
    local wVal = water == "r" and "r" or (Wire.Number(water, 999) or 0)
    local fVal = food == "r" and "r" or (Wire.Number(food, 999) or 0)
    local mapVal = Wire.Number(map, 99999) or 0
    local rankVal = Wire.Number(rank, 6) or 0
    local maxWF = ""
    if maxWater ~= nil or maxFood ~= nil then
        local mw = Wire.Number(maxWater, 7) or 0
        local mf = Wire.Number(maxFood, 7) or 0
        maxWF = tostring(mw) .. tostring(mf)
    end
    local rwVal = readyW ~= nil and Wire.Number(readyW, 127) or ""
    local rfVal = readyF ~= nil and Wire.Number(readyF, 127) or ""
    local claimVal = Wire.Text(claim)
    if not claimVal or not claimVal:match("^%u%d+$") or #claimVal > 9 then
        claimVal = "-"
    end
    return Wire.Encode("E", Wire.EATS_PROTO, on and "1" or "0", side, wVal, fVal, fee, mapVal, rankVal, maxWF, rwVal, rfVal, claimVal)
end

function Wire.FormatEatsRows(waterItem, waterStacks, foodItem, foodStacks)
    local parts = {}
    local total = 0
    local ws = Wire.Number(waterStacks, Wire.EATS_MAX_STACKS) or 0
    local fs = Wire.Number(foodStacks, Wire.EATS_MAX_STACKS) or 0
    if ws > 0 then
        local wKey = waterItem == "w" and "w" or Wire.Number(waterItem, 999999)
        if wKey ~= "w" and not (wKey and Wire.EATS_ITEMS[wKey] and Wire.EATS_ITEMS[wKey].kind == "water") then
            return nil
        end
        parts[#parts + 1] = tostring(wKey) .. "x" .. tostring(ws)
        total = total + ws
    end
    if fs > 0 then
        local fKey = foodItem == "f" and "f" or Wire.Number(foodItem, 999999)
        if fKey ~= "f" and not (fKey and Wire.EATS_ITEMS[fKey] and Wire.EATS_ITEMS[fKey].kind == "food") then
            return nil
        end
        parts[#parts + 1] = tostring(fKey) .. "x" .. tostring(fs)
        total = total + fs
    end
    if total < 1 or total > Wire.EATS_MAX_STACKS then return nil end
    return table.concat(parts, ","), total
end

function Wire.ParseEatsRows(raw)
    raw = Wire.Text(raw)
    if not raw or raw == "" then return nil end
    local rows, total = {}, 0
    for part in (raw .. ","):gmatch("(.-),") do
        local itemStr, stackStr = part:match("^([%w]+)x([1-6])$")
        if not itemStr or not stackStr then return nil end
        local stacks = tonumber(stackStr)
        local item = itemStr
        if itemStr ~= "w" and itemStr ~= "f" then
            local id = Wire.Number(itemStr, 999999)
            if not id or not Wire.EATS_ITEMS[id] then return nil end
            item = id
        end
        total = total + stacks
        if total > Wire.EATS_MAX_STACKS then return nil end
        rows[#rows + 1] = { item = item, stacks = stacks }
    end
    if total < 1 then return nil end
    return rows, total
end

local eatsDeclineWhy = { b = true, n = true, f = true, s = true, d = true }
local eatsCancelWhy = { c = true, o = true, t = true, r = true, h = true }
local eatsStages = { a = true, r = true, n = true, h = true }

function Wire.EncodeEatsOrder(sub, id, ...)
    sub = Wire.Text(sub)
    id = Wire.OrderID(id)
    if not sub or not id then return nil end
    local args = { sub, Wire.EATS_PROTO, id }
    local n = select("#", ...)
    for i = 1, n do
        local v = select(i, ...)
        args[#args + 1] = v == nil and "" or v
    end
    while #args > 3 and args[#args] == "" do
        args[#args] = nil
    end
    local msg = Wire.Encode("O", unpack(args))
    if not msg or #msg >= Wire.EATS_MAX_BYTES then return nil end
    return msg
end

function Wire.DecodeEatsOrder(fields)
    local sub = Wire.Text(fields[1])
    if Wire.Text(fields[2]) ~= Wire.EATS_PROTO then return nil end
    local id = Wire.OrderID(fields[3])
    if not sub or not id then return nil end
    if sub == "o" then
        local map = Wire.Number(fields[4], 99999)
        local rows, total = Wire.ParseEatsRows(fields[5])
        if not map or map < 1 or not rows then return nil end
        local level = fields[6] and fields[6] ~= "" and Wire.Number(fields[6], 99) or nil
        local rest = (fields[7] == "1" and true) or (fields[7] == "0" and false) or nil
        return { sub = "o", id = id, map = map, rows = rows, rowsText = fields[5], stacks = total, level = level, rest = rest }
    elseif sub == "a" then
        local scroll = fields[4] and fields[4] ~= "" and Wire.Number(fields[4], 2) or nil
        return { sub = "a", id = id, scroll = scroll }
    elseif sub == "d" then
        local why = Wire.Text(fields[4])
        if not why or not eatsDeclineWhy[why] then return nil end
        return { sub = "d", id = id, why = why }
    elseif sub == "x" then
        local why = Wire.Text(fields[4])
        if not why or not eatsCancelWhy[why] then return nil end
        return { sub = "x", id = id, why = why }
    elseif sub == "w" then
        local map = Wire.Number(fields[4], 99999)
        local x = Wire.Number(fields[5], 1000)
        local y = Wire.Number(fields[6], 1000)
        if not map or map < 1 or not x or not y then return nil end
        return { sub = "w", id = id, map = map, x = x / 1000, y = y / 1000, cap = fields[7] == "1", rest = fields[8] == "1" }
    elseif sub == "m" then
        local stage = Wire.Text(fields[4])
        if not stage or not eatsStages[stage] then return nil end
        local map = fields[5] and fields[5] ~= "" and Wire.Number(fields[5], 99999) or nil
        local x = fields[6] and fields[6] ~= "" and Wire.Number(fields[6], 1000) or nil
        local y = fields[7] and fields[7] ~= "" and Wire.Number(fields[7], 1000) or nil
        local scroll = fields[9] and fields[9] ~= "" and Wire.Number(fields[9], 2) or nil
        return { sub = "m", id = id, stage = stage, map = map, x = x and x / 1000, y = y and y / 1000, cap = fields[8] == "1", scroll = scroll }
    elseif sub == "g" then
        return { sub = "g", id = id }
    elseif sub == "t" then
        local stars = Wire.Number(fields[4], 5)
        if not stars or stars < 1 then return nil end
        local tag = fields[5] and fields[5] ~= "" and Wire.Number(fields[5], 99) or nil
        return { sub = "t", id = id, stars = stars, tag = tag }
    end
    return nil
end
