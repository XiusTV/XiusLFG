local _, ns = ...
local Rides, Fn = ns.Rides, ns.Fn
local Wire = Rides.Wire
local now = GetTime
local frame = CreateFrame("Frame")
local drivers, requests, outgoing = {}, {}, {}
local registered, preferred = {}, {}
local ride, driver, pump, maintenance, discoverTimer
local lastSend, lastDiscovery, lastBeacon, lastReply = -math.huge, -math.huge, -math.huge, -math.huge
local config
local watchedRows = setmetatable({}, {__mode = "k"})

function Rides.Watch(row)
    if row then watchedRows[row] = true end
end

Rides.drivers, Rides.requests = drivers, requests

function Rides.Settings()
    local db = Fn.OptionsDB()
    if type(db.rides) ~= "table" then
        db.rides = { enabled = false, WUBER = true, WYFT = true }
    end
    return db.rides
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
    return ride, driver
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

local function queue(prefix, kind, channel, target, ...)
    if not enabled(prefix) or not (C_Timer and C_Timer.NewTimer and C_ChatInfo and C_ChatInfo.SendAddonMessage)
        or not usePrefix(prefix) or #outgoing >= 40 then return false end
    local text = Wire.Encode(kind, ...)
    if not text then return false end
    outgoing[#outgoing + 1] = {prefix = prefix, text = text, channel = channel, target = target}
    if not pump then
        local sent = pumpQueue()
        if sent == false then return false end
    end
    return true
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
    return queue(prefix, "D", channel, target, driver.destination, map, x, y, price,
        "Portal", "open", 1, "", faction() or "", "2.3.0", "", "", "1", currentRealm(), "1")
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
    for key, row in pairs(requests) do
        if row.expires <= t then requests[key], changedRows = nil, true end
    end
    if ride and ride.state == "requested" and ride.expires <= t then
        direct(ride, "C", ride.id, "t")
        ride.state = "timed out"
        changedRows = true
    elseif ride and ride.state == "requested" and ride.retry and ride.retry <= t then
        ride.retry = nil
        requestWire(ride)
    end
    if driver and t - lastBeacon >= 60 then
        lastBeacon = broadcast("D") and t or t - 55
    end
    if changedRows then changed() end
end

local function scheduleMaintenance()
    if maintenance or not (C_Timer and C_Timer.NewTimer) then return end
    local function tick()
        maintenance = nil
        if not enabled() then return end
        expire()
        if driver or next(drivers) or next(requests) or (ride and ride.state == "requested") then
            scheduleMaintenance()
        end
    end
    maintenance = C_Timer.NewTimer(2, tick)
end

function Rides.Discover(silent)
    if not enabled() or not (C_Timer and C_Timer.NewTimer) or now() - lastDiscovery < 20 then return false end
    lastDiscovery = now()
    local waiting = {}
    for prefix in pairs(Wire.networks) do
        if enabled(prefix) then
            local id = room(prefix)
            if id then
                queue(prefix, "Q", "CHANNEL", id)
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
                if id then queue(prefix, "Q", "CHANNEL", id) end
            end
        end)
    end
    if not silent then
        changed("Finding drivers on the enabled networks.")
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
    local word = count == 1 and "driver" or "drivers"
    local suffix = discovered and " (scanning...)" or ""
    changed("Refreshed · " .. count .. " " .. word .. suffix)
    return true
end

local function safeDestination(dest)
    dest = Wire.Text(dest)
    if not dest or not dest:find("%S") or #dest > 60 or dest:find("[%z\1-\31|~]") then return nil end
    return dest
end

function Rides.Open(destination, fare)
    destination, fare = safeDestination(destination), Wire.Number(fare, 99999999)
    if not enabled() or not destination or not fare or not (C_Timer and C_Timer.NewTimer) then return false end
    driver = {destination = destination, fare = fare}
    for prefix in pairs(Wire.networks) do if enabled(prefix) then join(prefix) end end
    lastBeacon = now() - 60
    scheduleMaintenance()
    changed("Driver listing is open.")
    return true
end

function Rides.Close()
    if not driver then return end
    driver = nil
    broadcast("X")
    changed("Driver listing closed.")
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

function Rides.Acknowledge(kind)
    if not ride or terminal[ride.state] or ride.state == "requested" or (kind ~= "Y" and kind ~= "L") then return false end
    local ok = direct(ride, kind, ride.id)
    if ok then changed(kind == "L" and "Arrival reported." or "Summon acceptance reported.") end
    return ok
end

local function hearDriver(prefix, key, peer, kind, f)
    local entryKey = prefix .. ":" .. key
    if kind == "X" then
        drivers[entryKey] = nil
    else
        local row = Wire.Beacon(f)
        if row and row.paused then
            drivers[entryKey] = nil
            changed()
            return
        end
        local side = faction()
        if not row or (side and row.faction ~= "" and row.faction ~= side) then return end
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
    for entryKey, row in pairs(drivers) do
        local _, rowKey = Wire.Peer(row.peer)
        if rowKey == missingKey then
            drivers[entryKey] = nil
            updated = true
        end
    end
    if updated then
        changed("Driver " .. missing .. " is offline.")
    end
    return updated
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
    if ride and not enabled(ride.prefix) then ride = nil end
    if enabled() and (enabled("WUBER") or enabled("WYFT")) then
        frame:RegisterEvent("CHAT_MSG_ADDON")
        frame:RegisterEvent("CHAT_MSG_SYSTEM")
    else
        frame:UnregisterEvent("CHAT_MSG_ADDON")
        frame:UnregisterEvent("CHAT_MSG_SYSTEM")
        driver = nil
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
