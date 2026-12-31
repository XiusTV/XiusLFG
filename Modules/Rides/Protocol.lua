local _, ns = ...

local Rides = ns.Rides or {}
ns.Rides = Rides
local Wire = {}
Rides.Wire = Wire

Wire.networks = {
    WUBER = { title = "Wuber / Open Market", root = "Wuber", legacy = "WuberNet" },
    WYFT = { title = "Wyft", root = "Wyft", legacy = "WyftNet" },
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
        destination = fields[1], fare = price, service = fields[6], state = fields[7],
        faction = fields[10], map = Wire.Number(fields[2], 999999),
        x = x and x / 1000, y = y and y / 1000, seats = Wire.Number(fields[9], 40),
    }
end
