local _, ns = ...
local Rides, Wire = ns.Rides, ns.Rides.Wire
local Model = { network = "ALL", search = "", selected = nil }
Rides.FinderModel = Model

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

function Model.SetSearch(value)
    Model.search = Wire.Text(value) or ""
end

function Model.SelectLocation(value)
    value = Wire.Text(value)
    if not value then
        return
    end
    Model.search = value
    Rides.Form.destination = value
end

function Model.SelectDriver(key)
    key = Wire.Text(key)
    local row = key and Rides.drivers[key]
    if not row then
        return false
    end
    local prefix = Wire.Text(row.prefix)
    local peer = Wire.Text(row.peer)
    local destination = Wire.Text(row.destination)
    local fareCopper = Wire.Number(row.fare, 99999999)
    local fare = fareCopper and Wire.FormatFare(fareCopper) or nil
    if not prefix or not peer or not destination or not fare then
        return false
    end
    Rides.Form.listing = key
    Rides.Form.network = prefix
    Rides.Form.peer = peer
    Rides.Form.destination = destination
    Rides.Form.fare = fare
    Rides.Form.fareCopper = fareCopper
    Rides.InvalidFare.fare = nil
    Model.selected = key
    return true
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
        if safeKey and prefix and peer and destination and fare and db[prefix] ~= false
            and (Model.network == "ALL" or Model.network == prefix)
            and (query == ""
                or destination:lower():find(query, 1, true)
                or peer:lower():find(query, 1, true)
                or prefix:lower():find(query, 1, true)) then
            entries[#entries + 1] = {
                key = safeKey,
                prefix = prefix,
                peer = peer,
                destination = destination,
                fare = fare,
                fareCopper = fareCopper,
            }
        end
    end
    table.sort(entries, function(a, b)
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
