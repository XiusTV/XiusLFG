local _, ns = ...
local Rides, Wire = ns.Rides, ns.Rides.Wire
local Model = { network = "ALL", service = "ALL", search = "", selected = nil, trustedOnly = false }
Rides.FinderModel = Model

local TRUST_RANK = { FRIEND = 1, GUILD = 2, RECENT = 3 }
local SERVICE_LABELS = {
    SUMMON = "SUMMON",
    PORTAL = "PORTAL",
    EATS = "FOOD/WATER",
}
local SERVICE_FILTER_TITLES = {
    ALL = "All",
    SUMMON = "Summons",
    PORTAL = "Portals",
    EATS = "Food & Water",
}

local ALLIANCE_LOCATIONS = {
    "Stormwind",
    "Ironforge",
    "Darnassus",
    "Gadgetzan",
    "Booty Bay",
    "Light's Hope Chapel",
    "Marshal's Refuge",
    "Everlook",
}

local HORDE_LOCATIONS = {
    "Orgrimmar",
    "Undercity",
    "Thunder Bluff",
    "Gadgetzan",
    "Booty Bay",
    "Light's Hope Chapel",
    "Marshal's Refuge",
    "Everlook",
}

local MIXED_LOCATIONS = {
    "Stormwind",
    "Ironforge",
    "Orgrimmar",
    "Undercity",
    "Gadgetzan",
    "Booty Bay",
    "Light's Hope Chapel",
    "Marshal's Refuge",
}

Model.DEFAULT_LOCATIONS = {
    Alliance = ALLIANCE_LOCATIONS,
    Horde = HORDE_LOCATIONS,
    Neutral = MIXED_LOCATIONS,
}

function Model.EnabledNetworks()
    local db = Rides.Settings()
    local wuber = db.WUBER ~= false
    local wyft = db.WYFT ~= false
    return wuber, wyft
end

function Model.ActiveNetworksLabel()
    local wuber, wyft = Model.EnabledNetworks()
    if wuber and wyft then
        return "Wuber + Wyft"
    elseif wuber then
        return "Wuber / Open Market"
    elseif wyft then
        return "Wyft"
    end
    return "No Networks"
end

function Model.DefaultFilter()
    local wuber, wyft = Model.EnabledNetworks()
    if wuber and wyft then
        return "ALL"
    elseif wuber then
        return "WUBER"
    elseif wyft then
        return "WYFT"
    end
    return "ALL"
end

function Model.NormalizeFilter()
    local wuber, wyft = Model.EnabledNetworks()
    if Model.network == "WUBER" and not wuber then
        Model.network = wyft and "WYFT" or "ALL"
    elseif Model.network == "WYFT" and not wyft then
        Model.network = wuber and "WUBER" or "ALL"
    elseif Model.network == "ALL" and not (wuber and wyft) then
        if wuber then
            Model.network = "WUBER"
        elseif wyft then
            Model.network = "WYFT"
        end
    end
    if Rides.Form then
        if Rides.Form.network == "WUBER" and not wuber and wyft then
            Rides.Form.network = "WYFT"
        elseif Rides.Form.network == "WYFT" and not wyft and wuber then
            Rides.Form.network = "WUBER"
        end
    end
    return Model.network
end

function Model.Locations(factionOverride)
    local side = Wire.Text(factionOverride)
    if not side and UnitFactionGroup then
        side = Wire.Text(UnitFactionGroup("player"))
    end
    if side == "Alliance" then
        return ALLIANCE_LOCATIONS
    elseif side == "Horde" then
        return HORDE_LOCATIONS
    end
    return MIXED_LOCATIONS
end

function Model.SetFilter(network)
    if not Wire.Hidden(network) and (network == "ALL" or network == "WUBER" or network == "WYFT") then
        Model.network = network
    end
end

function Model.SetService(service)
    if not Wire.Hidden(service)
        and (service == "ALL" or service == "SUMMON" or service == "PORTAL" or service == "EATS") then
        Model.service = service
    end
end

function Model.ServiceLabel(service)
    return SERVICE_LABELS[service] or "SUMMON"
end

function Model.ServiceFilterTitle(service)
    return SERVICE_FILTER_TITLES[service or Model.service] or "All"
end

function Model.SetSearch(value)
    Model.search = Wire.Text(value) or ""
end

function Model.SetTrustedOnly(flag)
    Model.trustedOnly = flag and true or false
end

function Model.FormatRelativeAge(ts, nowEpoch)
    local seen = Wire.Number(ts, 9999999999)
    if not seen then return nil end
    local t = nowEpoch or (time and time()) or seen
    local diff = math.max(0, t - seen)
    if diff < 60 then
        return "just now"
    elseif diff < 3600 then
        return string.format("%dm ago", math.floor(diff / 60))
    elseif diff < 86400 then
        return string.format("%dh ago", math.floor(diff / 3600))
    end
    return string.format("%dd ago", math.floor(diff / 86400))
end

function Model.TrustTag(driverKey, nowEpoch)
    local raw = Wire.Text(driverKey)
    if not raw or raw == "" then
        return nil, nil, nil
    end
    local stripped = raw:gsub("^WUBER:", ""):gsub("^WYFT:", "")
        :gsub(":SUMMON$", ""):gsub(":PORTAL$", ""):gsub(":EATS$", "")
    local _, key = Wire.Peer(stripped)
    if not key then
        return nil, nil, nil
    end
    if Rides.friendsCache and Rides.friendsCache[key] then
        return "FRIEND", "Friend", nil
    end
    if Rides.guildCache and Rides.guildCache[key] then
        return "GUILD", "Guild", nil
    end
    local recent = Rides.RecentGroup and Rides.RecentGroup()
    local seen = recent and Wire.Number(recent[key], 9999999999)
    if seen then
        local t = nowEpoch or (time and time()) or seen
        local days = Wire.Number(Rides.Settings().recentExpiryDays, 365) or 7
        if (t - seen) <= (days * 86400) then
            return "RECENT", "Recent", seen
        end
    end
    return nil, nil, nil
end

function Model.SelectLocation(value)
    value = Wire.Text(value)
    if not value then
        return
    end
    Model.search = value
    Rides.Form.destination = value
end

local function formatEatsDestination(row)
    local mw = Wire.Number(row.maxWater, 7)
    local mf = Wire.Number(row.maxFood, 7)
    local rankStr = ""
    if mw and mf and (mw > 0 or mf > 0) then
        rankStr = string.format(" (R%d/R%d)", mw, mf)
    elseif mw and mw > 0 then
        rankStr = string.format(" (R%d)", mw)
    end
    local zoneName
    if row.map and C_Map and C_Map.GetMapInfo then
        local ok, info = pcall(C_Map.GetMapInfo, row.map)
        if ok and not Wire.Hidden(info) and type(info) == "table" then
            zoneName = Wire.Text(info.name)
        end
    end
    if zoneName and zoneName ~= "" then
        return "Food & Water" .. rankStr .. " · " .. zoneName
    end
    return "Food & Water" .. rankStr
end

function Model.SelectDriver(key)
    key = Wire.Text(key)
    local row = key and (Rides.drivers[key] or (Rides.eats and Rides.eats[key]))
    if not row then
        return false
    end
    local prefix = Wire.Text(row.prefix)
    local peer = Wire.Text(row.peer)
    local fareCopper = Wire.Number(row.fare, 99999999)
    local fare = fareCopper and Wire.FormatFare(fareCopper) or nil
    if not prefix or not peer or not fare then
        return false
    end
    local svc = Wire.Text(row.serviceType) or "SUMMON"
    local destination = (svc == "EATS") and formatEatsDestination(row) or Wire.Text(row.destination)
    if not destination then
        return false
    end
    Rides.Form.listing = key
    Rides.Form.serviceType = svc
    Rides.Form.network = prefix
    Rides.Form.peer = peer
    Rides.Form.destination = destination
    Rides.Form.fare = fare
    Rides.Form.fareCopper = fareCopper
    if svc == "EATS" then
        Rides.Form.eatsFee = fare
        Rides.InvalidFare.eatsFee = nil
        Rides.Form.eatsWaterRank = Wire.Number(row.maxWater, 7) or Rides.Form.eatsWaterRank or 7
        Rides.Form.eatsFoodRank = Wire.Number(row.maxFood, 7) or Rides.Form.eatsFoodRank or 7
        if (Wire.Number(Rides.Form.eatsWaterStacks, 6) or 0) == 0
            and (Wire.Number(Rides.Form.eatsFoodStacks, 6) or 0) == 0 then
            Rides.Form.eatsWaterStacks = 4
            Rides.Form.eatsFoodStacks = 2
        end
    end
    Rides.InvalidFare.fare = nil
    Model.selected = key
    return true
end

local function matchesQuery(query, destination, peer, prefix, svc, svcLabel)
    if query == "" then return true end
    return destination:lower():find(query, 1, true)
        or peer:lower():find(query, 1, true)
        or prefix:lower():find(query, 1, true)
        or svc:lower():find(query, 1, true)
        or svcLabel:lower():find(query, 1, true)
end

function Model.List()
    Model.NormalizeFilter()
    local entries = {}
    local db = Rides.Settings()
    local query = (Wire.Text(Model.search) or ""):lower()
    for key, row in pairs(Rides.drivers) do
        local prefix = Wire.Text(row.prefix)
        local peer = Wire.Text(row.peer)
        local destination = Wire.Text(row.destination)
        local safeKey = Wire.Text(key)
        local fareCopper = Wire.Number(row.fare, 99999999)
        local fare = fareCopper and Wire.FormatFare(fareCopper) or nil
        local svc = Wire.Text(row.serviceType) or "SUMMON"
        local svcLabel = Model.ServiceLabel(svc)
        if safeKey and prefix and peer and destination and fare and db[prefix] ~= false
            and (Model.network == "ALL" or Model.network == prefix)
            and (Model.service == "ALL" or Model.service == svc)
            and matchesQuery(query, destination, peer, prefix, svc, svcLabel) then
            local trust, trustLabel, trustSeen = Model.TrustTag(peer)
            if not Model.trustedOnly or trust ~= nil then
                entries[#entries + 1] = {
                    key = safeKey,
                    prefix = prefix,
                    peer = peer,
                    destination = destination,
                    fare = fare,
                    fareCopper = fareCopper,
                    serviceType = svc,
                    serviceLabel = svcLabel,
                    trust = trust,
                    trustLabel = trustLabel,
                    trustSeen = trustSeen,
                }
            end
        end
    end
    if Rides.eats then
        for key, row in pairs(Rides.eats) do
            local prefix = Wire.Text(row.prefix)
            local peer = Wire.Text(row.peer)
            local safeKey = Wire.Text(key)
            local fareCopper = Wire.Number(row.fare, 99999999)
            local fare = fareCopper and Wire.FormatFare(fareCopper) or nil
            local svc = "EATS"
            local svcLabel = Model.ServiceLabel(svc)
            local destination = formatEatsDestination(row)
            if safeKey and prefix and peer and fare and db[prefix] ~= false
                and (Model.network == "ALL" or Model.network == prefix)
                and (Model.service == "ALL" or Model.service == svc)
                and matchesQuery(query, destination, peer, prefix, svc, svcLabel) then
                local trust, trustLabel, trustSeen = Model.TrustTag(peer)
                if not Model.trustedOnly or trust ~= nil then
                    entries[#entries + 1] = {
                        key = safeKey,
                        prefix = prefix,
                        peer = peer,
                        destination = destination,
                        fare = fare,
                        fareCopper = fareCopper,
                        serviceType = svc,
                        serviceLabel = svcLabel,
                        water = row.water,
                        food = row.food,
                        maxWater = row.maxWater,
                        maxFood = row.maxFood,
                        rank = row.rank,
                        trust = trust,
                        trustLabel = trustLabel,
                        trustSeen = trustSeen,
                    }
                end
            end
        end
    end
    local prioritize = db.prioritizeTrusted ~= false
    table.sort(entries, function(a, b)
        if prioritize then
            local ra = (a.trust and TRUST_RANK[a.trust]) or 4
            local rb = (b.trust and TRUST_RANK[b.trust]) or 4
            if ra ~= rb then
                return ra < rb
            end
        end
        if a.destination ~= b.destination then
            return a.destination < b.destination
        end
        if a.fareCopper ~= b.fareCopper then
            return a.fareCopper < b.fareCopper
        end
        return a.key < b.key
    end)
    return entries
end

function Model.Summary()
    local entries = Model.List()
    local count = #entries
    local word = count == 1 and "driver" or "drivers"
    if Model.service == "PORTAL" then
        word = count == 1 and "portal" or "portals"
    elseif Model.service == "EATS" then
        word = count == 1 and "mage" or "mages"
    end
    local netLabel
    if Model.network == "WUBER" then
        netLabel = "Wuber / Open Market"
    elseif Model.network == "WYFT" then
        netLabel = "Wyft"
    else
        netLabel = Model.ActiveNetworksLabel()
    end
    return string.format("%d %s online · %s", count, word, netLabel), count
end
