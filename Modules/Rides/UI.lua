local _, ns = ...
local Rides = ns.Rides
local Wire = Rides.Wire

local form = {
    network = "WUBER", serviceType = "SUMMON", driverServiceType = "SUMMON",
    fare = "1g", eta = "0", position = "1",
    destination = "", peer = "", driverDestination = "", driverFare = "1g",
    eatsWaterRank = 7, eatsWaterStacks = 4, eatsFoodRank = 7, eatsFoodStacks = 2,
    eatsFee = "50s",
    stage = "summoning", phase = "c",
}
Rides.Form = form
local serviceItems = {
    {value = "SUMMON", text = "Summon"},
    {value = "PORTAL", text = "Mage Portal"},
    {value = "EATS", text = "Food & Water"},
}
local networkItems = {
    {value = "WUBER", text = "Wuber / Open Market"},
    {value = "WYFT", text = "Wyft"},
}
local stageItems = {
    {value = "queue", text = "Queue position"}, {value = "invited", text = "Invited"},
    {value = "summoning", text = "Summoning"}, {value = "portal", text = "Portal sent"},
    {value = "arrived", text = "Arrived"}, {value = "paid", text = "Paid"},
    {value = "done", text = "Complete"}, {value = "failed", text = "Failed"},
}

local ritualItems = {
    {value = "q", text = "Queued"}, {value = "t", text = "Targeted"}, {value = "c", text = "Casting"},
    {value = "h", text = "Clicker helped"}, {value = "s", text = "Summon sent"}, {value = "f", text = "Failed"},
    {value = "w", text = "Waiting for clicker"},
}
local invalidFare = {}
Rides.InvalidFare = invalidFare

local function edit(api, label, key, help)
    api:AddEditBox(label, function() return form[key] end, function(value)
        form[key] = Wire.Text(value) or ""
    end, help)
end

local function fareEdit(api, label, key, optional, help)
    api:AddEditBox(label, function() return form[key] or "" end, function(value)
        value = Wire.Text(value)
        if not value then return end
        if optional and value:match("^%s*$") then form[key], invalidFare[key] = "", nil return end
        local copper = Wire.ParseFare(value)
        if not copper then
            invalidFare[key] = true
            print("Use format: 2g5s10c")
            return
        end
        form[key], invalidFare[key] = Wire.FormatFare(copper), nil
    end, "Example: 2g5s10c, 1g, or 50s. " .. (help or ""))
end

local function offerLabel(row)
    local formattedOffer = Wire.FormatFare(row.offer)
    local offer = formattedOffer and " · offer " .. formattedOffer or ""
    return (Wire.Text(row.peer) or "?") .. " · " .. (Wire.Text(row.destination) or "?")
        .. " · " .. (Wire.FormatFare(row.fare) or "?") .. offer
end

local function rows(source, describe)
    local result = {}
    for key, row in pairs(source) do
        result[#result + 1] = {value = key, text = describe(row)}
    end
    table.sort(result, function(a, b)
        if a.text == b.text then return a.value < b.value end
        return a.text < b.text
    end)
    return result
end

function Rides.BuildOptions(api, redraw)
    local db = Rides.Settings()
    api:AddSection("Ride Networks")
    api:AddCheckbox("Enable Rides", function() return db.enabled == true end, function(value)
        db.enabled = value
        Rides.Sync()
        redraw()
    end, "Enable the Rides tab's addon-message listener and discovery.")
    for i = 1, #networkItems do
        local network = networkItems[i]
        api:AddCheckbox(network.text, function() return db[network.value] ~= false end, function(value)
            db[network.value] = value
            Rides.Sync()
            redraw()
        end, network.value == "WUBER" and "Includes Wyft clients using Open Market." or "Uses Wyft's separate network.")
    end
    api:AddCheckbox("Prioritize trusted drivers", function() return db.prioritizeTrusted ~= false end, function(value)
        db.prioritizeTrusted = value and true or false
        Rides.Sync()
        redraw()
    end, "Sort Friends, Guild members, and Recent Groupmates to the top of the Open Drivers list while still showing all drivers.")
    if not db.enabled then return end

    api:AddDropdown("Request network", networkItems, function() return form.network end, function(value)
        form.network = value
        redraw()
    end)
    edit(api, "Discovery channel", "channel", "Optional. Enter the exact network channel used by your group. Blank uses a joined channel or the first faction channel.")
    api:AddButtonRow("Driver discovery", "Find Drivers", function()
        if form.channel and form.channel ~= "" and not Rides.SelectChannel(form.network, form.channel) then
            Rides.status = "Choose a valid channel name for the selected network."
        else
            Rides.SelectChannel(form.network, form.channel)
            Rides.Discover()
        end
        redraw()
    end, "Ask enabled ride networks for open driver listings. Use Refresh to display replies.")
    api:AddButtonRow("Listings and status", "Refresh", redraw)
    Rides.Watch(api:AddNote(function() return Rides.status or "" end))

    api:AddSection("Request a Ride")
    local items = rows(Rides.drivers, offerLabel)
    if #items > 0 then
        api:AddDropdown("Open drivers", items, function() return form.listing end, function(key)
            local row = Rides.drivers[key]
            if not row then return end
            form.listing, form.network, form.peer, form.destination, form.fare =
                key, row.prefix, row.peer, row.destination, Wire.FormatFare(row.fare)
            invalidFare.fare = nil
            redraw()
        end, "Select a driver's advertised destination and fare.")
    end
    edit(api, "Driver", "peer", "Enter the driver's full whisper name, or select an advertised driver.")
    edit(api, "Destination", "destination", "Use the destination as advertised by the driver.")
    fareEdit(api, "Maximum fare", "fare", false, "An acceptance above this amount is declined.")
    fareEdit(api, "Optional offer", "offer", true, "Leave blank to send the requested fare without a separate offer.")
    api:AddButtonRow("Request this ride", "Send Request", function()
        if invalidFare.fare or invalidFare.offer then print("Use format: 2g5s10c") return end
        if not Rides.Request(form.network, form.peer, form.destination, Wire.ParseFare(form.fare), Wire.ParseFare(form.offer)) then
            Rides.status = "Check the driver, fare, network and any active ride."
        end
        redraw()
    end)
    local ride, driver = Rides.State()
    if ride then
        Rides.Watch(api:AddNote(function()
            local active = Rides.State()
            if not active then return "" end
            local caption = offerLabel(active) .. " · " .. active.state
            if active.position then caption = caption .. " · Queue " .. active.position end
            if active.eta then caption = caption .. " · ETA " .. active.eta .. "s" end
            if active.phase then
                caption = caption .. " · Ritual " .. active.phase .. " " .. (active.clicks or 0) .. "/" .. (active.required or 0)
            end
            return caption
        end))
        api:AddButtonRow("Ride cancellation", "Cancel Ride", function() Rides.Cancel() redraw() end)
        api:AddButtonRow("After accepting the in-game summon", "Report Accepted", function() Rides.Acknowledge("Y") redraw() end)
        api:AddButtonRow("After arriving", "Report Arrival", function() Rides.Acknowledge("L") redraw() end)
    end

    api:AddSection("Drive")
    api:AddDropdown("Provider service", serviceItems, function() return form.driverServiceType end, function(value)
        form.driverServiceType = value
        redraw()
    end, "Advertise as a Warlock Summon driver, Mage Portal provider, or Conjured Food & Water courier.")
    edit(api, "Advertised destination", "driverDestination", "The destination displayed to riders on the selected networks (unused for Food & Water).")
    fareEdit(api, "Advertised fare", "driverFare", false, "Wyft accepts 0c for summons; Food & Water requires at least 1c (default 50s); stock Wuber hides summon fares below 1g.")
    local _, _, _, activeEatsProvider = Rides.State()
    local isOnline = (form.driverServiceType == "EATS") and (activeEatsProvider ~= nil) or (driver ~= nil)
    api:AddButtonRow(isOnline and "Provider listing open" or "Provider listing closed", isOnline and "Go Offline" or "Go Online", function()
        if form.driverServiceType == "EATS" then
            if activeEatsProvider then
                Rides.CloseEats()
            elseif invalidFare.driverFare then
                print("Use format: 2g5s10c")
                return
            elseif not Rides.OpenEats(Wire.ParseFare(form.driverFare)) then
                Rides.status = "Enter a valid Food & Water fee (at least 1c)."
            end
        else
            if driver then Rides.Close()
            elseif invalidFare.driverFare then print("Use format: 2g5s10c") return
            elseif not Rides.Open(form.driverDestination, Wire.ParseFare(form.driverFare), form.driverServiceType) then
                Rides.status = "Enter a destination and a valid fare."
            end
        end
        redraw()
    end)
    local requests = rows(Rides.requests, function(row)
        local progress = row.progress == "L" and " · Rider arrived" or row.progress == "Y" and " · Summon accepted" or ""
        return offerLabel(row) .. " · " .. row.state .. progress
    end)
    if #requests == 0 then return end
    api:AddDropdown("Ride requests", requests, function() return form.request end,
        function(value) form.request = value redraw() end)
    fareEdit(api, "Accepted fare", "acceptedFare", true, "Leave blank to accept the rider's requested fare.")
    edit(api, "ETA in seconds", "eta")
    api:AddButtonRow("Confirm the rider's fare", "Accept Request",
        function()
            if invalidFare.acceptedFare then print("Use format: 2g5s10c") return end
            Rides.Accept(form.request, Wire.ParseFare(form.acceptedFare), form.eta) redraw()
        end)
    api:AddDropdown("Progress update", stageItems, function() return form.stage end, function(value) form.stage = value end)
    edit(api, "Queue position", "position")
    api:AddButtonRow("Report progress to the rider", "Send Update",
        function() Rides.DriverUpdate(form.request, form.stage, form.position, form.eta) redraw() end)
    api:AddDropdown("Ritual progress", ritualItems, function() return form.phase end, function(value) form.phase = value end)
    edit(api, "Clicks received", "clicks")
    edit(api, "Clicks needed", "clicksNeeded")
    api:AddButtonRow("Report the current ritual", "Send Ritual Update",
        function() Rides.RitualUpdate(form.request, form.phase, form.clicks, form.clicksNeeded) end)
    api:AddButtonRow("Decline or cancel the selected ride", "Decline / Cancel",
        function() if form.request then Rides.Cancel(form.request) end redraw() end)
end
