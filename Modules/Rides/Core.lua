local _, ns = ...
local Rides, Fn = ns.Rides, ns.Fn
local Wire = Rides.Wire
local now = GetTime
local frame = CreateFrame("Frame")
local drivers, requests, outgoing = {}, {}, {}
local eats, eatsOrders = {}, {}
local registered, preferred = {}, {}
local ride, driver, eatsOrder, eatsProvider, pump, maintenance, discoverTimer
local lastSend, lastDiscovery, lastBeacon, lastReply = -math.huge, -math.huge, -math.huge, -math.huge
local lastEatsBeacon, lastEatsReply = -math.huge, -math.huge
local config
local watchedRows = setmetatable({}, {__mode = "k"})
local friendsCache, guildCache = {}, {}
local RECENT_GROUP_CAP = 100
local DEFAULT_RECENT_DAYS = 7

function Rides.Watch(row)
    if row then watchedRows[row] = true end
end

Rides.drivers, Rides.requests = drivers, requests
Rides.eats, Rides.eatsOrders = eats, eatsOrders
Rides.friendsCache, Rides.guildCache = friendsCache, guildCache

function Rides.Settings()
    local db = Fn.OptionsDB()
    if type(db.rides) ~= "table" then
        db.rides = { enabled = false, WUBER = true, WYFT = true, prioritizeTrusted = true, recentExpiryDays = DEFAULT_RECENT_DAYS }
    end
    if db.rides.prioritizeTrusted == nil then db.rides.prioritizeTrusted = true end
    if not db.rides.recentExpiryDays then db.rides.recentExpiryDays = DEFAULT_RECENT_DAYS end
    return db.rides
end

function Rides.RecentGroup()
    local store = (Fn.EnsureCharDB and Fn.EnsureCharDB()) or Rides.Settings()
    if type(store.ridesRecentGroup) ~= "table" then
        store.ridesRecentGroup = {}
    end
    return store.ridesRecentGroup
end

function Rides.PruneRecentGroup(nowEpoch)
    local recent = Rides.RecentGroup()
    local t = nowEpoch or (time and time()) or 0
    local days = Wire.Number(Rides.Settings().recentExpiryDays, 365) or DEFAULT_RECENT_DAYS
    local cutoff = t - (days * 86400)
    local keys = {}
    for k, seen in pairs(recent) do
        local ts = Wire.Number(seen, 9999999999)
        if not ts or ts < cutoff then
            recent[k] = nil
        else
            keys[#keys + 1] = k
        end
    end
    if #keys > RECENT_GROUP_CAP then
        table.sort(keys, function(a, b) return (recent[a] or 0) > (recent[b] or 0) end)
        for i = RECENT_GROUP_CAP + 1, #keys do
            recent[keys[i]] = nil
        end
    end
    return recent
end

local function enabled(prefix)
    local settings = config or Rides.Settings()
    return settings.enabled == true and (not prefix or (Wire.networks[prefix] and settings[prefix] ~= false))
end

local function changed(status)
    Rides.status = status or Rides.status
    for row in pairs(watchedRows) do
        local visible = row:IsVisible()
        if not Wire.Hidden(visible) and visible and row.Refresh then row:Refresh() end
    end
end

function Rides.State()
    return ride, driver, eatsOrder, eatsProvider
end

local function stop(timer)
    if timer then timer:Cancel() end
end

local function usePrefix(prefix)
    if registered[prefix] then return true end
    if not C_ChatInfo or not C_ChatInfo.RegisterAddonMessagePrefix then return false end
    local ok, result = pcall(C_ChatInfo.RegisterAddonMessagePrefix, prefix)
    registered[prefix] = ok and not Wire.Hidden(result) and result ~= false
    return registered[prefix]
end

local function sendNow(prefix, text, channel, target)
    local ok, result = pcall(C_ChatInfo.SendAddonMessage, prefix, text, channel, target)
    if not ok or Wire.Hidden(result) or result == false then return false end
    if type(result) == "number" and result ~= 0 then return false end
    return true
end

local function pumpQueue()
    pump = nil
    if not enabled() then return end
    while #outgoing > 0 and not enabled(outgoing[1].prefix) do table.remove(outgoing, 1) end
    local item = outgoing[1]
    if not item then return end
    local wait = 1 - (now() - lastSend)
    if wait > 0 then
        pump = C_Timer.NewTimer(wait, pumpQueue)
        return
    end
    table.remove(outgoing, 1)
    lastSend = now()
    local ok = sendNow(item.prefix, item.text, item.channel, item.target)
    if not ok then changed("A ride packet was rejected by the client.") end
    if #outgoing > 0 then pump = C_Timer.NewTimer(1, pumpQueue) end
    return ok
end

local function queueRaw(prefix, text, channel, target)
    if not enabled(prefix) or not text or not (C_Timer and C_Timer.NewTimer and C_ChatInfo and C_ChatInfo.SendAddonMessage)
        or not usePrefix(prefix) or #outgoing >= 40 then return false end
    outgoing[#outgoing + 1] = {prefix = prefix, text = text, channel = channel, target = target}
    if not pump then
        local sent = pumpQueue()
        if sent == false then return false end
    end
    return true
end

local function queue(prefix, kind, channel, target, ...)
    local text = Wire.Encode(kind, ...)
    if not text then return false end
    return queueRaw(prefix, text, channel, target)
end

local function direct(record, kind, ...)
    return queue(record.prefix, kind, "WHISPER", record.peer, ...)
end

local function faction()
    if not UnitFactionGroup then return nil end
    local value = Wire.Text(UnitFactionGroup("player"))
    if value == "Alliance" then return "A" end
    if value == "Horde" then return "H" end
end

local function currentName()
    if not UnitFullName then return nil, nil end
    local name, realm = UnitFullName("player")
    local _, base = Wire.Peer(name)
    local _, full = Wire.Peer(Wire.Text(name) and Wire.Text(realm) and name .. "-" .. realm)
    return base, full
end

local function currentRealm()
    return Wire.Text(GetRealmName and GetRealmName()) or ""
end

local function channelID(name)
    local ok, id = pcall(GetChannelName, name)
    id = ok and Wire.Number(id, 1000)
    if id and id > 0 then return id end
end

-- Honor channels the user already joined before requesting a new channel slot.
local function room(prefix)
    local network = Wire.networks[prefix]
    local chosen = preferred[prefix]
    if chosen then return channelID(chosen) end
    local channels = {pcall(GetChannelList)}
    if channels[1] then
        for i = 2, #channels, 3 do
            local id, name = Wire.Number(channels[i], 1000), Wire.Text(channels[i + 1])
            if id and id > 0 and Wire.Channel(prefix, name) then return id end
        end
    end
    return channelID(network.legacy)
end

function Rides.SelectChannel(prefix, name)
    if not enabled(prefix) then return false end
    if name == nil or name == "" then preferred[prefix] = nil return true end
    if not Wire.Channel(prefix, name) then return false end
    preferred[prefix] = name
    return true
end

local function join(prefix)
    if room(prefix) then return true end
    local joinFn = JoinTemporaryChannel or JoinChannelByName
    if not joinFn then return false end
    local network = Wire.networks[prefix]
    local side = faction()
    local name = preferred[prefix] or (side and network.root .. "Ride" .. side or network.legacy)
    return pcall(joinFn, name)
end

local function location()
    if not (C_Map and C_Map.GetBestMapForUnit and C_Map.GetPlayerMapPosition) then return "", "", "" end
    local ok, map = pcall(C_Map.GetBestMapForUnit, "player")
    map = ok and Wire.Number(map, 999999)
    if not map then return "", "", "" end
    local readable, point = pcall(C_Map.GetPlayerMapPosition, map, "player")
    if not readable or Wire.Hidden(point) or not point or type(point) ~= "table" or type(point.GetXY) ~= "function" then
        return map, "", ""
    end
    local valid, x, y = pcall(point.GetXY, point)
    if not valid or Wire.Hidden(x) or Wire.Hidden(y)
        or type(x) ~= "number" or type(y) ~= "number" or not (x >= 0 and x <= 1 and y >= 0 and y <= 1) then
        return map, "", ""
    end
    return map, math.floor(x * 1000 + 0.5), math.floor(y * 1000 + 0.5)
end

local function sendBeacon(prefix, channel, target)
    if not driver then return false end
    local price = driver.fare
    local map, x, y = location()
    local svc = (driver.serviceType == "PORTAL") and "Mage Portal" or "Summon"
    return queue(prefix, "D", channel, target, driver.destination, map, x, y, price,
        svc, "open", 1, "", faction() or "", "2.3.0", "", "", "1", currentRealm(), "1")
end

local function sendEatsBeacon(prefix, channel, target, isOn)
    if not eatsProvider then return false end
    local side = faction() or "A"
    local map = location()
    local mapNum = Wire.Number(map, 99999) or 0
    local text = Wire.EncodeEatsBeacon(
        isOn ~= false, side,
        eatsProvider.water or "r", eatsProvider.food or "r",
        eatsProvider.fee, mapNum, eatsProvider.rank or 0,
        eatsProvider.maxWater or 7, eatsProvider.maxFood or 7,
        eatsProvider.readyWater, eatsProvider.readyFood
    )
    return queueRaw(prefix, text, channel, target)
end

local function broadcastEats(isOn)
    local sent = false
    for prefix in pairs(Wire.networks) do
        if enabled(prefix) then
            local id = room(prefix)
            if id then
                local ok = sendEatsBeacon(prefix, "CHANNEL", id, isOn)
                sent = sent or ok
            end
        end
    end
    return sent
end

local function broadcast(kind)
    local sent = false
    for prefix in pairs(Wire.networks) do
        if enabled(prefix) then
            local id = room(prefix)
            if id then
                local ok
                if kind == "D" then ok = sendBeacon(prefix, "CHANNEL", id)
                else ok = queue(prefix, kind, "CHANNEL", id) end
                sent = sent or ok
            end
        end
    end
    return sent
end

local function requestWire(r)
    if r.offer then
        return direct(r, "R", r.id, r.destination, r.fare, 0, "", "2.3.0", "", r.offer)
    end
    return direct(r, "R", r.id, r.destination, r.fare, 0, "", "2.3.0")
end

local function expire()
    local t = now()
    local changedRows = false
    for key, row in pairs(drivers) do
        if row.expires <= t then drivers[key], changedRows = nil, true end
    end
    for key, row in pairs(eats) do
        if row.expires <= t then eats[key], changedRows = nil, true end
    end
    for key, row in pairs(requests) do
        if row.expires <= t then requests[key], changedRows = nil, true end
    end
    for key, row in pairs(eatsOrders) do
        if row.expires <= t then eatsOrders[key], changedRows = nil, true end
    end
    if ride and ride.state == "requested" and ride.expires <= t then
        direct(ride, "C", ride.id, "t")
        ride.state = "timed out"
        changedRows = true
    elseif ride and ride.state == "requested" and ride.retry and ride.retry <= t then
        ride.retry = nil
        requestWire(ride)
    end
    if eatsOrder and eatsOrder.state == "waiting" and eatsOrder.expires <= t then
        local txt = Wire.EncodeEatsOrder("x", eatsOrder.id, "t")
        queueRaw(eatsOrder.prefix, txt, "WHISPER", eatsOrder.peer)
        eatsOrder.state = "noanswer"
        changedRows = true
    elseif eatsOrder and eatsOrder.state == "accepted" and eatsOrder.expires <= t then
        local txt = Wire.EncodeEatsOrder("x", eatsOrder.id, "t")
        queueRaw(eatsOrder.prefix, txt, "WHISPER", eatsOrder.peer)
        eatsOrder.state = "timeout"
        changedRows = true
    end
    if driver and t - lastBeacon >= 60 then
        lastBeacon = broadcast("D") and t or t - 55
    end
    if eatsProvider and t - lastEatsBeacon >= 60 then
        lastEatsBeacon = broadcastEats(true) and t or t - 55
    end
    if changedRows then changed() end
end

local function scheduleMaintenance()
    if maintenance or not (C_Timer and C_Timer.NewTimer) then return end
    local function tick()
        maintenance = nil
        if not enabled() then return end
        expire()
        if driver or eatsProvider or next(drivers) or next(eats) or next(requests) or next(eatsOrders)
            or (ride and ride.state == "requested")
            or (eatsOrder and (eatsOrder.state == "waiting" or eatsOrder.state == "accepted")) then
            scheduleMaintenance()
        end
    end
    maintenance = C_Timer.NewTimer(2, tick)
end

function Rides.Discover(silent)
    if not enabled() or not (C_Timer and C_Timer.NewTimer) or now() - lastDiscovery < 20 then return false end
    lastDiscovery = now()
    local side = faction()
    local eatsAsk = side and Wire.EncodeEatsAsk(side) or nil
    local waiting = {}
    for prefix in pairs(Wire.networks) do
        if enabled(prefix) then
            local id = room(prefix)
            if id then
                queue(prefix, "Q", "CHANNEL", id)
                if eatsAsk then queueRaw(prefix, eatsAsk, "CHANNEL", id) end
            else
                join(prefix)
                waiting[prefix] = true
            end
        end
    end
    stop(discoverTimer)
    discoverTimer = nil
    if next(waiting) then
        discoverTimer = C_Timer.NewTimer(2, function()
            discoverTimer = nil
            for prefix in pairs(waiting) do
                local id = enabled(prefix) and room(prefix)
                if id then
                    queue(prefix, "Q", "CHANNEL", id)
                    if eatsAsk then queueRaw(prefix, eatsAsk, "CHANNEL", id) end
                end
            end
        end)
    end
    if not silent then
        changed("Finding drivers and mages on the enabled networks.")
    end
    return true
end

function Rides.Refresh()
    if not enabled() then
        changed("Enable Rides in settings to scan for drivers.")
        return false
    end
    expire()
    local discovered = Rides.Discover(true)
    local count = 0
    for _, row in pairs(drivers) do
        if enabled(row.prefix) then
            count = count + 1
        end
    end
    for _, row in pairs(eats) do
        if enabled(row.prefix) then
            count = count + 1
        end
    end
    local word = count == 1 and "listing" or "listings"
    local suffix = discovered and " (scanning...)" or ""
    changed("Refreshed · " .. count .. " " .. word .. suffix)
    return true
end

local function safeDestination(dest)
    dest = Wire.Text(dest)
    if not dest or not dest:find("%S") or #dest > 60 or dest:find("[%z\1-\31|~]") then return nil end
    return dest
end

function Rides.Open(destination, fare, serviceType)
    destination, fare = safeDestination(destination), Wire.Number(fare, 99999999)
    if not enabled() or not destination or not fare or not (C_Timer and C_Timer.NewTimer) then return false end
    local svc = (serviceType == "PORTAL") and "PORTAL" or "SUMMON"
    driver = {destination = destination, fare = fare, serviceType = svc}
    for prefix in pairs(Wire.networks) do if enabled(prefix) then join(prefix) end end
    lastBeacon = now() - 60
    scheduleMaintenance()
    changed(svc == "PORTAL" and "Portal listing is open." or "Driver listing is open.")
    return true
end

function Rides.Close()
    if not driver then return end
    driver = nil
    broadcast("X")
    changed("Driver listing closed.")
end

local function scanConjuredBags()
    if not GetItemCount then return "r", "r", 7, 7, nil, nil end
    local wTotal, fTotal, maxW, maxF, readyW, readyF = 0, 0, 0, 0, 0, 0
    for r = 1, 7 do
        local bitVal = 2 ^ (r - 1)
        local okW, wc = pcall(GetItemCount, Wire.EATS_WATER[r])
        wc = okW and Wire.Number(wc, 999) or 0
        if wc > 0 then
            wTotal = math.min(999, wTotal + wc)
            if wc >= Wire.EATS_STACK_SIZE then readyW = readyW + bitVal end
            if r > maxW then maxW = r end
        end
        local okF, fc = pcall(GetItemCount, Wire.EATS_FOOD[r])
        fc = okF and Wire.Number(fc, 999) or 0
        if fc > 0 then
            fTotal = math.min(999, fTotal + fc)
            if fc >= Wire.EATS_STACK_SIZE then readyF = readyF + bitVal end
            if r > maxF then maxF = r end
        end
    end
    if IsSpellKnown then
        for r = 1, 7 do
            local okSW, knownW = pcall(IsSpellKnown, Wire.EATS_WATER_SPELLS[r])
            if okSW and knownW and r > maxW then maxW = r end
            local okSF, knownF = pcall(IsSpellKnown, Wire.EATS_FOOD_SPELLS[r])
            if okSF and knownF and r > maxF then maxF = r end
        end
    end
    if maxW == 0 then maxW = 7 end
    if maxF == 0 then maxF = 7 end
    return (wTotal > 0 and wTotal or "r"), (fTotal > 0 and fTotal or "r"), maxW, maxF, readyW, readyF
end

function Rides.OpenEats(fee, waterStock, foodStock, maxWater, maxFood)
    fee = Wire.Number(fee, 99999999)
    if not enabled() or not fee or fee < 1 or not (C_Timer and C_Timer.NewTimer) then
        changed("Enter a valid Food & Water fee (at least 1c, e.g. 50s).")
        return false
    end
    local wStock, fStock, mw, mf, rw, rf = scanConjuredBags()
    eatsProvider = {
        fee = fee,
        water = waterStock ~= nil and waterStock or wStock,
        food = foodStock ~= nil and foodStock or fStock,
        maxWater = Wire.Number(maxWater, 7) or mw,
        maxFood = Wire.Number(maxFood, 7) or mf,
        readyWater = rw,
        readyFood = rf,
        rank = 0,
    }
    for prefix in pairs(Wire.networks) do if enabled(prefix) then join(prefix) end end
    lastEatsBeacon = now() - 60
    broadcastEats(true)
    scheduleMaintenance()
    changed("Food & Water listing is open.")
    return true
end

function Rides.CloseEats()
    if not eatsProvider then return end
    broadcastEats(false)
    eatsProvider = nil
    changed("Food & Water listing closed.")
end

function Rides.FormatAd(serviceType, destination, fareCopper)
    local svc = Wire.Text(serviceType) or "SUMMON"
    local fareNum = Wire.Number(fareCopper, 99999999)
    local fareStr = (fareNum and Wire.FormatFare(fareNum)) or "1g"
    local dest = safeDestination(destination) or "Capital"
    if svc == "EATS" then
        return "[XRide] Conjured food & water, up to 6 stacks for " .. fareStr .. ". I come to you. Whisper me."
    elseif svc == "PORTAL" then
        return "[XRide] Mage Portal to " .. dest .. " for " .. fareStr .. ". Whisper me."
    end
    return "[XRide] Summon to " .. dest .. " for " .. fareStr .. ". Whisper me."
end

local letters = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz"
local function rideID()
    local chars = {}
    for i = 1, 6 do
        local index = math.random(#letters)
        chars[i] = letters:sub(index, index)
    end
    return table.concat(chars)
end

local terminal = { ["timed out"]=true, cancelled=true, declined=true, paid=true, done=true, failed=true }

function Rides.Request(prefix, target, destination, fare, offer)
    if not enabled(prefix) then
        changed("Selected ride network is disabled.")
        return false
    end
    local peer, key = Wire.Peer(target)
    if not peer or not key then
        changed("Enter a valid driver name.")
        return false
    end
    local my, full = currentName()
    if key == my or key == full then
        changed("You cannot request a ride from yourself.")
        return false
    end
    destination = safeDestination(destination)
    if not destination then
        changed("Enter a valid destination.")
        return false
    end
    fare = Wire.Number(fare, 99999999)
    if not fare then
        changed("Enter a valid fare (e.g. 2g5s10c).")
        return false
    end
    if ride and not terminal[ride.state] then
        if ride.state == "requested" then
            direct(ride, "C", ride.id)
            ride = nil
        else
            local msg = "Active ride with " .. (ride.peer or "?") .. " (" .. tostring(ride.state) .. "). Cancel it first."
            changed(msg)
            return false
        end
    end
    offer = Wire.Number(offer, 99999999)
    local r = {prefix=prefix, peer=peer, key=key, id=rideID(), destination=destination,
        fare=fare, offer=offer, expires=now()+40, retry=now()+8, state="requested"}
    if not requestWire(r) then
        changed("Could not send ride request. Check network settings.")
        return false
    end
    ride = r
    scheduleMaintenance()
    changed("Ride requested from " .. peer .. ".")
    return true
end

function Rides.Accept(key, fare, eta)
    local r = requests[key]
    if not r or r.state ~= "requested" then return false end
    fare = Wire.Number(fare, 99999999) or r.fare
    eta = Wire.Number(eta, 3600) or 0
    if fare > (r.offer or r.fare) then
        changed("The fare exceeds the amount requested by the rider.")
        return false
    end
    if not direct(r, "A", r.id, fare, eta) then return false end
    r.fare, r.eta, r.state, r.expires = fare, eta, "accepted", now() + 1800
    changed("Accepted. Invite and summon using the game's normal controls.")
    return true
end

local stages = { invited=true, summoning=true, portal=true, arrived=true, paid=true, done=true, failed=true }
function Rides.DriverUpdate(key, stage, position, eta)
    local r = requests[key]
    if not r or r.state == "requested" or terminal[r.state] then return false end
    if stage == "queue" then
        position = Wire.Number(position, 40)
        return position and position >= 1 and direct(r, "P", r.id, position, Wire.Number(eta, 3600) or 0)
    end
    if not stages[Wire.Text(stage)] or not direct(r, "S", r.id, stage) then return false end
    r.state = stage
    if terminal[stage] then r.expires = now() + 30 end
    changed("Ride updated.")
    return true
end

function Rides.Cancel(key)
    local r = key and requests[key] or (not key and ride)
    if not r or terminal[r.state] then return false end
    local ok
    if key then
        ok = direct(r, "N", r.id, "busy")
    else
        ok = direct(r, "C", r.id)
    end
    if not ok then return false end
    r.state, r.expires = "cancelled", now() + 30
    changed("Ride cancelled.")
    return true
end

local ritualPhases = { q=true, t=true, c=true, h=true, s=true, f=true, w=true }
function Rides.RitualUpdate(key, phase, clicks, required)
    local r = requests[key]
    if not r or terminal[r.state] or r.state == "requested" or not ritualPhases[Wire.Text(phase)] then
        return false
    end
    return direct(r, "G", r.id, phase, Wire.Number(clicks, 9) or 0, Wire.Number(required, 9) or 0, "", 0)
end

local eatsTerminal = {
    declined=true, busy=true, stock=true, noanswer=true,
    cancelled=true, mcancel=true, bcancel=true, off=true,
    reach=true, handover=true, timeout=true, delivered=true, gone=true,
}

local orderChars = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789"
local function orderID()
    local chars = {}
    for i = 1, 6 do
        local index = math.random(#orderChars)
        chars[i] = orderChars:sub(index, index)
    end
    return table.concat(chars)
end

function Rides.OrderEats(prefix, target, waterItem, waterStacks, foodItem, foodStacks, fee)
    if not enabled(prefix) then
        changed("Selected ride network is disabled.")
        return false
    end
    local peer, key = Wire.Peer(target)
    if not peer or not key then
        changed("Enter a valid mage name.")
        return false
    end
    local my, full = currentName()
    if key == my or key == full then
        changed("You cannot order Food & Water from yourself.")
        return false
    end
    local rowsText, totalStacks = Wire.FormatEatsRows(waterItem, waterStacks, foodItem, foodStacks)
    if not rowsText then
        changed("Select 1 to 6 total stacks of water/food.")
        return false
    end
    if eatsOrder and not eatsTerminal[eatsOrder.state] then
        if eatsOrder.state == "waiting" then
            local cancelMsg = Wire.EncodeEatsOrder("x", eatsOrder.id, "c")
            queueRaw(eatsOrder.prefix, cancelMsg, "WHISPER", eatsOrder.peer)
            eatsOrder = nil
        else
            changed("Active Food & Water order with " .. (eatsOrder.peer or "?") .. " (" .. tostring(eatsOrder.state) .. "). Cancel it first.")
            return false
        end
    end
    local map = location()
    local mapNum = Wire.Number(map, 99999)
    if not mapNum or mapNum < 1 then
        mapNum = (faction() == "H") and 1454 or 1453
    end
    local level = UnitLevel and Wire.Number(UnitLevel("player"), 99) or nil
    local resting = IsResting and (IsResting() and "1" or "0") or nil
    local id = orderID()
    local wireMsg = Wire.EncodeEatsOrder("o", id, mapNum, rowsText, level, resting)
    if not wireMsg or not queueRaw(prefix, wireMsg, "WHISPER", peer) then
        changed("Could not send Food & Water order.")
        return false
    end
    local entry = eats[prefix .. ":" .. key .. ":EATS"]
    local feeCopper = Wire.Number(fee, 99999999) or (entry and entry.fare) or Wire.EATS_DEFAULT_FEE
    eatsOrder = {
        prefix = prefix, peer = peer, key = key, id = id,
        rowsText = rowsText, stacks = totalStacks, fare = feeCopper,
        state = "waiting", expires = now() + 45,
    }
    scheduleMaintenance()
    changed("Food & Water ordered from " .. peer .. ".")
    return true
end

function Rides.AcceptEats(orderKey, scrollState)
    local o = eatsOrders[orderKey]
    if not o or o.state ~= "waiting" then return false end
    local msg = Wire.EncodeEatsOrder("a", o.id, scrollState ~= nil and scrollState or 0)
    if not msg or not queueRaw(o.prefix, msg, "WHISPER", o.peer) then return false end
    o.state, o.expires = "accepted", now() + 1800
    changed("Accepted Food & Water order from " .. o.peer .. ".")
    return true
end

function Rides.DeclineEats(orderKey, why)
    local o = eatsOrders[orderKey]
    if not o or eatsTerminal[o.state] then return false end
    local msg = Wire.EncodeEatsOrder("d", o.id, why or "d")
    if not msg or not queueRaw(o.prefix, msg, "WHISPER", o.peer) then return false end
    o.state, o.expires = (why == "s" and "stock") or (why == "b" and "busy") or "declined", now() + 30
    changed("Declined Food & Water order.")
    return true
end

function Rides.CancelEats(orderKey, why)
    local o = orderKey and eatsOrders[orderKey] or (not orderKey and eatsOrder)
    if not o or eatsTerminal[o.state] then return false end
    local msg = Wire.EncodeEatsOrder("x", o.id, why or "c")
    if not msg or not queueRaw(o.prefix, msg, "WHISPER", o.peer) then return false end
    o.state, o.expires = "cancelled", now() + 30
    changed("Food & Water order cancelled.")
    return true
end

function Rides.EatsStage(orderKey, stage)
    local o = eatsOrders[orderKey]
    if not o or o.state ~= "accepted" then return false end
    local map, x, y = location()
    local mapNum = Wire.Number(map, 99999)
    local msg
    if mapNum and mapNum >= 1 and type(x) == "number" and type(y) == "number" then
        msg = Wire.EncodeEatsOrder("m", o.id, stage, mapNum, x, y)
    else
        msg = Wire.EncodeEatsOrder("m", o.id, stage, "", "", "")
    end
    if not msg or not queueRaw(o.prefix, msg, "WHISPER", o.peer) then return false end
    o.stage = stage
    changed("Food & Water stage updated.")
    return true
end

function Rides.ConfirmEatsDelivery()
    if not eatsOrder or eatsTerminal[eatsOrder.state] or eatsOrder.state == "waiting" then return false end
    local msg = Wire.EncodeEatsOrder("g", eatsOrder.id)
    if not msg or not queueRaw(eatsOrder.prefix, msg, "WHISPER", eatsOrder.peer) then return false end
    eatsOrder.state = "delivered"
    changed("Food & Water delivery confirmed.")
    return true
end

function Rides.RateEats(stars, tag)
    if not eatsOrder or eatsOrder.state ~= "delivered" then return false end
    local s = Wire.Number(stars, 5)
    if not s or s < 1 then return false end
    local msg = Wire.EncodeEatsOrder("t", eatsOrder.id, s, tag or "")
    if not msg or not queueRaw(eatsOrder.prefix, msg, "WHISPER", eatsOrder.peer) then return false end
    changed("Food & Water rating sent.")
    return true
end

function Rides.Acknowledge(kind)
    if not ride or terminal[ride.state] or ride.state == "requested" or (kind ~= "Y" and kind ~= "L") then return false end
    local ok = direct(ride, kind, ride.id)
    if ok then changed(kind == "L" and "Arrival reported." or "Summon acceptance reported.") end
    return ok
end

local function clearDriverKeys(prefix, key)
    local base = prefix .. ":" .. key
    drivers[base] = nil
    drivers[base .. ":SUMMON"] = nil
    drivers[base .. ":PORTAL"] = nil
end

local function hearDriver(prefix, key, peer, kind, f)
    if kind == "X" then
        clearDriverKeys(prefix, key)
    else
        local row = Wire.Beacon(f)
        if row and row.paused then
            clearDriverKeys(prefix, key)
            changed()
            return
        end
        local side = faction()
        if not row or (side and row.faction ~= "" and row.faction ~= side) then return end
        local svc = row.serviceType or "SUMMON"
        local entryKey = prefix .. ":" .. key .. ":" .. svc
        row.prefix, row.peer, row.expires = prefix, peer, now() + 150
        if not drivers[entryKey] then
            local count = 0
            for _ in pairs(drivers) do count = count + 1 end
            if count >= 250 then return end
        end
        drivers[entryKey] = row
        scheduleMaintenance()
    end
    changed()
end

local function hearRequest(prefix, peer, key, id, f)
    local rid = prefix .. ":" .. key .. ":" .. id
    local existing = requests[rid]
    if existing then
        if existing.state == "accepted" and now() - (existing.replied or -math.huge) >= 8 then
            existing.replied = now()
            direct(existing, "A", id, existing.fare, existing.eta)
        end
        return
    end
    if not driver then
        queue(prefix, "N", "WHISPER", peer, id, "closed")
        return
    end
    local fare = Wire.Number(f[3], 99999999)
    local rawDest = Wire.Text(f[2])
    local destination = (not rawDest or rawDest == "") and driver.destination or safeDestination(rawDest)
    if not fare or not destination or f[9] == "g" then return end
    if destination:lower() ~= driver.destination:lower() then
        queue(prefix, "N", "WHISPER", peer, id, "closed")
        return
    end
    local count = 0
    for _, request in pairs(requests) do
        if request.prefix == prefix and request.key == key and not terminal[request.state] then return end
        count = count + 1
    end
    if count >= 20 then
        queue(prefix, "N", "WHISPER", peer, id, "full")
        return
    end
    requests[rid] = {prefix=prefix, peer=peer, key=key, id=id, destination=destination, fare=fare,
        offer=Wire.Number(f[8], 99999999), state="requested", expires=now()+40}
    scheduleMaintenance()
    changed("New ride request from " .. peer .. ".")
end

local function hearRide(r, kind, f)
    if kind == "A" and r.state == "requested" then
        local fare = Wire.Number(f[2], 99999999)
        if not fare then return end
        if fare > (r.offer or r.fare) then
            direct(r, "C", r.id)
            r.state = "declined"
            changed("Driver fare exceeded your offer. The ride was cancelled.")
            return
        end
        r.fare, r.eta, r.state = fare, Wire.Number(f[3], 3600), "accepted"
    elseif kind == "N" and (r.state == "requested" or r.state == "accepted" or r.state == "invited") then
        r.state = "declined"
        r.detail = (f[3] == "closed") and "closed" or f[2]
    elseif kind == "C" then
        r.state = "cancelled"
    elseif kind == "S" and (f[2] == "gift" or f[2] == "crew") then
        r.fare, r.detail = 0, f[2]
        if r.state == "requested" then r.state = "accepted" end
    elseif r.state == "requested" then
        return
    elseif kind == "S" then
        local stage = (f[2] == "waiting") and "portal" or f[2]
        if not stages[stage] then return end
        r.state, r.payee = stage, Wire.Peer(f[3])
    elseif kind == "P" then
        r.position, r.eta = Wire.Number(f[2], 40), Wire.Number(f[3], 3600)
    elseif kind == "G" then
        r.phase, r.clicks, r.required = f[2], Wire.Number(f[3], 9), Wire.Number(f[4], 9)
    else
        return
    end
    changed()
end

local function hearEats(prefix, key, peer, channel, f)
    local row = Wire.EatsBeacon(f)
    if not row then return end
    local side = faction()
    if side and row.faction ~= side then return end
    if row.ask then
        if not eatsProvider then return end
        if channel == "WHISPER" then
            sendEatsBeacon(prefix, "WHISPER", peer, true)
        elseif now() - lastEatsReply >= 15
            and (channel == "CHANNEL" or channel == "GUILD" or channel == "PARTY" or channel == "RAID") then
            lastEatsReply = now()
            sendEatsBeacon(prefix, "WHISPER", peer, true)
        end
        return
    end
    if channel ~= "CHANNEL" and channel ~= "WHISPER" then return end
    local entryKey = prefix .. ":" .. key .. ":EATS"
    if row.paused then
        eats[entryKey] = nil
        changed()
        return
    end
    row.prefix, row.peer, row.expires = prefix, peer, now() + 150
    if not eats[entryKey] then
        local count = 0
        for _ in pairs(eats) do count = count + 1 end
        if count >= 50 then return end
    end
    eats[entryKey] = row
    scheduleMaintenance()
    changed()
end

local eatsDeclineState = { b = "busy", f = "busy", s = "stock", n = "noanswer", d = "declined" }
local eatsCancelState = { c = "mcancel", o = "off", t = "timeout", r = "reach", h = "handover" }

local function hearEatsOrder(prefix, peer, key, f)
    local msg = Wire.DecodeEatsOrder(f)
    if not msg then return end
    local oid = prefix .. ":" .. key .. ":" .. msg.id
    if msg.sub == "o" then
        if not eatsProvider then
            queueRaw(prefix, Wire.EncodeEatsOrder("d", msg.id, "b"), "WHISPER", peer)
            return
        end
        if eatsOrders[oid] then return end
        local waitingCount = 0
        for _, row in pairs(eatsOrders) do
            if row.state == "waiting" then waitingCount = waitingCount + 1 end
        end
        if waitingCount >= 3 then
            queueRaw(prefix, Wire.EncodeEatsOrder("d", msg.id, "f"), "WHISPER", peer)
            return
        end
        eatsOrders[oid] = {
            prefix = prefix, peer = peer, key = key, id = msg.id,
            map = msg.map, rows = msg.rows, rowsText = msg.rowsText, stacks = msg.stacks,
            level = msg.level, rest = msg.rest, fare = eatsProvider.fee,
            state = "waiting", expires = now() + 45,
        }
        scheduleMaintenance()
        changed("New Food & Water order from " .. peer .. ".")
        return
    end
    if eatsOrder and not eatsTerminal[eatsOrder.state]
        and eatsOrder.id == msg.id and eatsOrder.key == key and eatsOrder.prefix == prefix then
        if msg.sub == "a" and eatsOrder.state == "waiting" then
            eatsOrder.state, eatsOrder.scroll, eatsOrder.expires = "accepted", msg.scroll, now() + 1800
            changed("Food & Water order accepted by " .. peer .. ".")
        elseif msg.sub == "d" then
            eatsOrder.state = eatsDeclineState[msg.why] or "declined"
            changed("Food & Water order " .. eatsOrder.state .. ".")
        elseif msg.sub == "x" then
            eatsOrder.state = eatsCancelState[msg.why] or "mcancel"
            changed("Food & Water order cancelled (" .. eatsOrder.state .. ").")
        elseif msg.sub == "m" and eatsOrder.state == "accepted" then
            eatsOrder.stage, eatsOrder.map, eatsOrder.x, eatsOrder.y = msg.stage, msg.map, msg.x, msg.y
            if msg.scroll ~= nil then eatsOrder.scroll = msg.scroll end
            changed()
        end
        return
    end
    local row = eatsOrders[oid]
    if not row or eatsTerminal[row.state] then return end
    if msg.sub == "x" then
        row.state, row.expires = "bcancel", now() + 30
        changed("Food & Water order cancelled by " .. peer .. ".")
    elseif msg.sub == "g" then
        row.state, row.expires = "delivered", now() + 30
        changed("Food & Water delivery confirmed by " .. peer .. ".")
    elseif msg.sub == "w" then
        row.buyerMap, row.buyerX, row.buyerY = msg.map, msg.x, msg.y
        changed()
    elseif msg.sub == "t" then
        row.stars, row.tag = msg.stars, msg.tag
        changed()
    end
end

function Rides.Receive(prefix, message, channel, sender, channelName)
    prefix, channel = Wire.Text(prefix), Wire.Text(channel)
    if not enabled(prefix) then return end
    local peer, key = Wire.Peer(sender)
    if not key then return end
    local my, full = currentName()
    if key == my or key == full then return end
    local kind, f = Wire.Decode(message)
    if not kind then return end
    if channel == "CHANNEL" and not Wire.Channel(prefix, channelName) then return end
    if kind == "E" then
        hearEats(prefix, key, peer, channel, f)
        return
    end
    if kind == "O" then
        if channel == "WHISPER" then
            hearEatsOrder(prefix, peer, key, f)
        end
        return
    end
    if kind == "Q" and driver then
        if channel == "WHISPER" then
            sendBeacon(prefix, "WHISPER", peer)
            return
        elseif now() - lastReply >= 15
            and (channel == "CHANNEL" or channel == "GUILD" or channel == "PARTY" or channel == "RAID") then
            lastReply = now()
            sendBeacon(prefix, "WHISPER", peer)
            return
        end
        return
    end
    if (channel == "CHANNEL" or channel == "WHISPER") and (kind == "D" or kind == "X") then
        hearDriver(prefix, key, peer, kind, f)
        return
    end
    if channel ~= "WHISPER" then return end
    local id = Wire.ID(f[1])
    if not id then return end
    if kind == "R" then
        hearRequest(prefix, peer, key, id, f)
    elseif ride and not terminal[ride.state] and ride.id == id and ride.key == key and ride.prefix == prefix then
        hearRide(ride, kind, f)
    else
        local row = requests[prefix .. ":" .. key .. ":" .. id]
        if not row or terminal[row.state] then return end
        if kind == "C" then
            row.state, row.expires = "cancelled", now() + 30
        elseif row.state ~= "requested" and (kind == "Y" or kind == "L") then
            row.progress = kind
        else
            return
        end
        changed()
    end
end

local function matchOfflinePlayer(msg)
    msg = Wire.Text(msg)
    if not msg then return nil end
    local tmpl = Wire.Text(_G.ERR_CHAT_PLAYER_NOT_FOUND_S)
    if tmpl then
        local pat = "^" .. tmpl:gsub("([%^%$%(%)%%%.%[%]%*%+%-%?])", "%%%1"):gsub("%%%%s", "(.+)") .. "$"
        local name = msg:match(pat)
        if name then return name end
    end
    return msg:match("^No player named '([^']+)'")
end

function Rides.HandleSystemMessage(msg)
    local missing = matchOfflinePlayer(msg)
    if not missing then return false end
    local _, missingKey = Wire.Peer(missing)
    if not missingKey then return false end
    local updated = false
    if ride and ride.state == "requested" and ride.key == missingKey then
        ride = nil
        updated = true
    end
    if eatsOrder and eatsOrder.state == "waiting" and eatsOrder.key == missingKey then
        eatsOrder.state = "gone"
        eatsOrder = nil
        updated = true
    end
    for entryKey, row in pairs(drivers) do
        local _, rowKey = Wire.Peer(row.peer)
        if rowKey == missingKey then
            drivers[entryKey] = nil
            updated = true
        end
    end
    for entryKey, row in pairs(eats) do
        local _, rowKey = Wire.Peer(row.peer)
        if rowKey == missingKey then
            eats[entryKey] = nil
            updated = true
        end
    end
    if updated then
        changed("Driver " .. missing .. " is offline.")
    end
    return updated
end

local function wipeTable(t)
    for k in pairs(t) do t[k] = nil end
end

function Rides.RefreshFriends()
    wipeTable(friendsCache)
    if C_FriendList and C_FriendList.GetNumFriends and C_FriendList.GetFriendInfoByIndex then
        local okN, count = pcall(C_FriendList.GetNumFriends)
        count = okN and Wire.Number(count, 500) or 0
        for i = 1, count do
            local okI, info = pcall(C_FriendList.GetFriendInfoByIndex, i)
            if okI and not Wire.Hidden(info) and type(info) == "table" then
                local _, key = Wire.Peer(info.name)
                if key then friendsCache[key] = true end
            end
        end
    end
    if C_BattleNet and C_BattleNet.GetFriendAccountInfo then
        local total = 0
        if BNGetNumFriends then
            local okB, n = pcall(BNGetNumFriends)
            total = okB and Wire.Number(n, 500) or 0
        end
        for i = 1, total do
            local okA, acc = pcall(C_BattleNet.GetFriendAccountInfo, i)
            if okA and not Wire.Hidden(acc) and type(acc) == "table" then
                local game = acc.gameAccountInfo
                if not Wire.Hidden(game) and type(game) == "table" then
                    local prog = Wire.Text(game.clientProgram)
                    if not prog or prog == "WoW" then
                        local _, key = Wire.Peer(game.characterName)
                        if key then friendsCache[key] = true end
                    end
                end
            end
        end
    end
end

function Rides.RefreshGuild()
    wipeTable(guildCache)
    if not (IsInGuild and IsInGuild() and GetNumGuildMembers and GetGuildRosterInfo) then
        return
    end
    local okN, count = pcall(GetNumGuildMembers)
    count = okN and Wire.Number(count, 2000) or 0
    for i = 1, count do
        local okG, name = pcall(GetGuildRosterInfo, i)
        if okG then
            local _, key = Wire.Peer(name)
            if key then guildCache[key] = true end
        end
    end
end

function Rides.RecordGroupMembers(nowEpoch)
    if not GetNumGroupMembers or not UnitName then return end
    local okN, count = pcall(GetNumGroupMembers)
    count = okN and Wire.Number(count, 40) or 0
    if count <= 1 then return end
    local inRaid = IsInRaid and IsInRaid()
    local prefix = inRaid and "raid" or "party"
    local limit = inRaid and count or (count - 1)
    local my, full = currentName()
    local t = nowEpoch or (time and time()) or 0
    local recent = Rides.RecentGroup()
    for i = 1, limit do
        local okU, first, last = pcall(UnitName, prefix .. i)
        if okU then
            local cleanFirst = Wire.Text(first)
            local cleanLast = Wire.Text(last)
            local combined = cleanFirst and (cleanLast and cleanLast ~= "" and (cleanFirst .. "-" .. cleanLast) or cleanFirst) or nil
            local _, key = Wire.Peer(combined)
            if key and key ~= my and key ~= full then
                recent[key] = t
            end
        end
    end
    Rides.PruneRecentGroup(t)
end

function Rides.RefreshTrust()
    Rides.RefreshFriends()
    Rides.RefreshGuild()
    Rides.RecordGroupMembers()
    Rides.PruneRecentGroup()
end

function Rides.Sync()
    config = Rides.Settings()
    for prefix in pairs(Wire.networks) do
        if enabled(prefix) then usePrefix(prefix) end
    end
    for i = #outgoing, 1, -1 do
        if not enabled(outgoing[i].prefix) then table.remove(outgoing, i) end
    end
    for key, row in pairs(requests) do if not enabled(row.prefix) then requests[key] = nil end end
    for key, row in pairs(drivers) do if not enabled(row.prefix) then drivers[key] = nil end end
    for key, row in pairs(eats) do if not enabled(row.prefix) then eats[key] = nil end end
    for key, row in pairs(eatsOrders) do if not enabled(row.prefix) then eatsOrders[key] = nil end end
    if ride and not enabled(ride.prefix) then ride = nil end
    if eatsOrder and not enabled(eatsOrder.prefix) then eatsOrder = nil end
    if enabled() and (enabled("WUBER") or enabled("WYFT")) then
        frame:RegisterEvent("CHAT_MSG_ADDON")
        frame:RegisterEvent("CHAT_MSG_SYSTEM")
        frame:RegisterEvent("FRIENDLIST_UPDATE")
        frame:RegisterEvent("BN_FRIEND_INFO_CHANGED")
        frame:RegisterEvent("GUILD_ROSTER_UPDATE")
        frame:RegisterEvent("GROUP_ROSTER_UPDATE")
        Rides.RefreshTrust()
    else
        frame:UnregisterEvent("CHAT_MSG_ADDON")
        frame:UnregisterEvent("CHAT_MSG_SYSTEM")
        frame:UnregisterEvent("FRIENDLIST_UPDATE")
        frame:UnregisterEvent("BN_FRIEND_INFO_CHANGED")
        frame:UnregisterEvent("GUILD_ROSTER_UPDATE")
        frame:UnregisterEvent("GROUP_ROSTER_UPDATE")
        driver = nil
        eatsProvider = nil
        stop(pump)
        stop(maintenance)
        stop(discoverTimer)
        pump, maintenance, discoverTimer = nil, nil, nil
    end
    changed()
    if Rides.SyncFinder then Rides.SyncFinder() end
end

frame:SetScript("OnEvent", function(self, event, prefix, message, channel, sender, _, _, localID, name)
    if event == "PLAYER_LOGIN" then
        self:UnregisterEvent("PLAYER_LOGIN")
        Rides.Sync()
    elseif event == "CHAT_MSG_SYSTEM" then
        Rides.HandleSystemMessage(prefix)
    elseif event == "FRIENDLIST_UPDATE" or event == "BN_FRIEND_INFO_CHANGED" then
        Rides.RefreshFriends()
        changed()
    elseif event == "GUILD_ROSTER_UPDATE" then
        Rides.RefreshGuild()
        changed()
    elseif event == "GROUP_ROSTER_UPDATE" then
        Rides.RecordGroupMembers()
        changed()
    elseif event == "CHAT_MSG_ADDON" then
        if Wire.Text(channel) == "CHANNEL" and not Wire.Text(name) then
            local id = Wire.Number(localID, 1000)
            if id then
                local ok, _, actual = pcall(GetChannelName, id)
                if ok then name = Wire.Text(actual) end
            end
        end
        Rides.Receive(prefix, message, channel, sender, name)
    end
end)
if IsLoggedIn and IsLoggedIn() then Rides.Sync() else frame:RegisterEvent("PLAYER_LOGIN") end
