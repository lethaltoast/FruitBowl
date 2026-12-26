--!nonstrict
-- FruitBowl Play. All gameplay is driven by VISE 0.9.10 on the script tick.
-- A home tile and an in-phone shortcut are both available without a bridge.
local Play = {}
Play.__index = Play
local Phone = require("phone_app")
local Routes = require("fruitbowl_routes")
local NightRun = require("fruitbowl_arcade")
local UI = require("game_ui")
local H = require("vise_helpers")
local OVERLAY_TOKEN = 0x46504C59 -- FPLY
local FILTERS = { "All", "Peds", "Cars", "Devices" }
local PARENT = {
    night = "games",
    arcade = "games",
    intel = "scanner",
    receipt = "intel",
    course = "rush",
    track = "course",
    course_confirm = "course",
    replace = "garage",
    city = "tools",
    balances = "tools",
    tune = "scanner",
}
local WEATHER = { "", "CLEAR", "RAIN", "THUNDER", "FOG", "SNOW" }
local HOURS, RADII, SCALES = {}, {}, {}
for hour = 0, 23 do
    table.insert(HOURS, string.format("%02d:00", hour))
end
for radius = 6, 30 do
    table.insert(RADII, tostring(radius) .. " m")
end
for pct = 70, 145, 5 do
    table.insert(SCALES, tostring(pct) .. "%")
end

local function number(n)
    return type(n) == "number" and n == n and math.abs(n) < 1e9
end

local function read(key, default)
    if vise.storage then
        local ok, v = pcall(vise.storage.get, key)
        if ok and type(v) == type(default) then
            if type(default) == "number" then
                if number(v) and v >= 0 and v % 1 == 0 then
                    return v
                end
            elseif #v == 18 and string.match(v, "^0[xX]%x+$") then
                return v
            end
        end
    end
    return default
end

local function write(key, val)
    if vise.storage then
        pcall(vise.storage.set, key, val)
    end
end

local function pressed(btn, key)
    return vise.input.just_pressed(key) or vise.input.pad_just_pressed(btn)
end

local function valid_model(hash)
    if type(hash) ~= "string" or #hash ~= 18 or not string.match(hash, "^0[xX]%x+$") then
        return false
    end
    local ok, vehicle = pcall(vise.native.call, "STREAMING::IS_MODEL_A_VEHICLE", "u64->b", hash)
    return ok and vehicle == true
end

local function driver()
    local ped = H.player_ped()
    if not ped then
        return nil
    end
    local vehicle = H.current_vehicle(ped)
    if not vehicle then
        return nil
    end
    local ok, seat = pcall(vise.native.call, "VEHICLE::GET_PED_IN_VEHICLE_SEAT", "h,i32->h", vehicle, -1)
    if ok and seat == ped then
        return ped, vehicle
    end
    return nil
end

local function distance(x, y, tx, ty)
    return math.sqrt((x - tx) ^ 2 + (y - ty) ^ 2)
end

function Play.new(api)
    local self = setmetatable({
        api = api,
        nextTile = 0,
        requestId = 0,
        age = 0,
        cooldown = 0,
        slot = 1,
        slots = {},
        paused = false,
        page = "main",
        best = read("play_arcade_best", 0),
        paceMap = read("play_pace_map", 1) == 1,
        nightBest = read("play_night_best", 0),
        wins = read("play_dispatch_wins", 0),
        filter = math.clamp(math.floor(read("vcos_scan_filter", 0)), 0, 3),
        lastMessage = "",
        untilTime = 0,
    }, Play)
    for i = 1, 3 do
        self.slots[i] = read("play_car_" .. i, "")
    end
    self.routes = Routes.new(self, driver)
    self.app = Phone.create_app({
        id = "fruitbowl_play",
        title = "FruitBowl Play",
        subtitle = "Street desk",
        theme = {
            header_bg = { 0.10, 0.12, 0.22, 1 },
            accent = { 0.39, 0.96, 0.72, 1 },
            row_selected = {
                0.13,
                0.31,
                0.32,
                1,
            },
        },
        on_back = function()
            self:back()
        end,
    })
    return self
end

function Play:setPaceMap(enabled)
    self.paceMap = enabled
    write("play_pace_map", if enabled then 1 else 0)
end

function Play:notify(s)
    self.lastMessage, self.untilTime = s, self.age + 3
    vise.log("[FruitBowl Play] " .. s)
end

function Play:register()
    if self.tile or self.nextTile > self.age or not vise.gameui or not vise.gameui.available() then
        return
    end
    self.nextTile = self.age + 10
    local id = Phone.register_home({
        id = "fruitbowl_play",
        label = "Play",
        icon_path = "fruitbowl_icons/ricer_icon.png",
        on_open = function()
            self:open()
        end,
    })
    if type(id) == "number" then
        self.tile = id
    end
end

-- VISE drops a claim when the grid rebuilds. Respect a different app's
-- overlay, and reacquire ours only while the phone is actually in use.
function Play:claim()
    local phone = vise.gameui and vise.gameui.phone
    if not phone or type(phone.overlay_set) ~= "function" then
        return true
    end
    if type(phone.screen_state) == "function" then
        local ok, state = pcall(phone.screen_state)
        if ok and type(state) == "table" then
            if state.native_overlay_busy then
                self.claimed = state.overlay_token == OVERLAY_TOKEN
                return self.claimed
            end
            if not state.home_active then
                return true
            end
            self.claimed = false
        end
    end
    if not self.claimed then
        local ok, owned = pcall(phone.overlay_set, OVERLAY_TOKEN, true, "FruitBowl Play")
        self.claimed = ok and owned == true
    end
    return self.claimed
end

function Play:open()
    if self.app.visible or not self:claim() then
        return
    end
    self.app.visible = true
    self.ignoreUntil = self.age + 0.18
    self:show("main")
end

function Play:close()
    if self.claimed and vise.gameui and vise.gameui.phone then
        pcall(vise.gameui.phone.overlay_set, OVERLAY_TOKEN, false)
    end
    self.claimed = false
    self.app.visible = false
    self.routes.proposed = nil
    self:leaveGame()
    self.intelUntil = nil
    self.intel = nil
    self.page = "main"
end

function Play:back()
    if self.page == "main" then
        self:close()
    else
        self:leaveGame()
        self:show(PARENT[self.page] or "main")
    end
end

function Play:nightStart()
    self.page = "night"
    self.app.subtitle = "Night Run"
    self.night = NightRun.new(self.nightBest, self.age * 1000 + 37)
end

function Play:saveScore()
    if self.night and self.night.best > self.nightBest then
        self.nightBest = self.night.best
        write("play_night_best", self.nightBest)
    end
end

function Play:leaveGame()
    self:saveScore()
    self.night = nil
    self.arcade = nil
end

local function statusPage(page)
    return page == "intel" or page == "receipt"
end

function Play:requestIntel(receipt)
    self.requestId = self.requestId % 1000000 + 1
    self.intel = nil
    self.intelUntil = self.age + 1.5
    self:show(if receipt then "receipt" else "intel")
    if vise.events and vise.events.emit then
        pcall(vise.events.emit, "vcos:query", { version = 1, request = self.requestId })
    end
end

-- A preview 2 response has no receipt. Never let optional data replace a
-- valid basic status, or use any phone response to initiate a transaction.
local function readReceipt(data)
    if data.atmTotal == nil then
        return nil
    end
    for key, maximum in pairs({
        atmTotal = 4500,
        atmPaid = 4500,
        atmMatched = 3,
        atmUncertain = 3,
        atmSeconds = 35,
    }) do
        local v = data[key]
        if not number(v) or v % 1 ~= 0 or v < 0 or v > maximum then
            return nil
        end
    end
    local remaining = 3 - data.atmUncertain - data.bundles
    local maximum = if remaining > 0 then math.floor(data.atmTotal / 3) * remaining + data.atmTotal % 3 else 0
    if
        data.atmTotal < 750
        or data.atmPaid > maximum
        or remaining < 0
        or (data.bundles == 0) ~= (data.atmSeconds == 0)
    then
        return nil
    end
    return {
        total = data.atmTotal,
        paid = data.atmPaid,
        matched = data.atmMatched,
        uncertain = data.atmUncertain,
        seconds = data.atmSeconds,
    }
end

function Play:receiveIntel(data)
    if
        not self.app.visible
        or not statusPage(self.page)
        or not self.intelUntil
        or self.age >= self.intelUntil
        or type(data) ~= "table"
        or data.version ~= 1
        or data.request ~= self.requestId
        or self.intel ~= nil
    then
        return
    end
    local snapshot = {}
    for key, maximum in pairs({
        xp = 999999,
        points = 6,
        phase = 2,
        seconds = 60,
        bundles = 3,
        portrait = 1,
        contracts = 999999,
    }) do
        local v = data[key]
        if not number(v) or v < 0 or v % 1 ~= 0 or v > maximum then
            return
        end
        snapshot[key] = v
    end
    snapshot.receipt = readReceipt(data)
    self.intel = snapshot
end

function Play:updateIntel()
    if statusPage(self.page) and self.intelUntil and (self.intel or self.age >= self.intelUntil) then
        self.intelUntil = nil
        self:show(self.page)
    end
end

function Play:show(page)
    self.page = page
    if not statusPage(page) then
        self.intelUntil = nil
        self.intel = nil
    end
    if page == "main" or page == "scanner" then
        self.filter = math.clamp(read("vcos_scan_filter", self.filter), 0, 3)
    end
    local rows = {}
    local function action(label, fn, detail)
        table.insert(rows, { kind = "action", label = label, detail = detail, on_select = fn })
    end
    local function info(s)
        table.insert(rows, { kind = "info", label = s })
    end
    local function choice(label, labels, value, selectValue)
        table.insert(
            rows,
            { kind = "choice", label = label, choices = labels, value = value, on_change = selectValue }
        )
    end
    local function link(label, destination)
        action(label, function()
            self:show(destination)
        end)
    end
    local function back()
        self:back()
    end
    if page == "main" then
        self.app.subtitle = "Street desk"
        action("Dispatch", function()
            self:show("rush")
        end, if self.run
            then "LIVE"
            else tostring(self.wins) .. (if self.wins == 1 then " win" else " wins"))
        action("Garage", function()
            self:show("garage")
        end, "3 slots")
        action("Arcade", function()
            self:show("games")
        end, "2 games")
        action("vcOS", function()
            self:show("scanner")
        end, FILTERS[self.filter + 1])
        action("Pit stop", function()
            self.api.repair()
        end)
        link("Services", "tools")
        action("Close", function()
            self:close()
        end)
    elseif page == "games" then
        self.app.subtitle = "Arcade"
        action("Night Run", function()
            self:nightStart()
        end, "Best " .. self.nightBest)
        action("Pulse", function()
            self:arcadeStart()
        end, "Best " .. self.best)
        action("Back", back)
    elseif page == "intel" then
        self.app.subtitle = "vcOS   /   Status"
        local data = self.intel
        if data then
            info(
                string.format(
                    "%d XP   /   %d %s",
                    data.xp,
                    data.points,
                    if data.points == 1 then "pt" else "pts"
                )
            )
            info("Shadow wins   " .. data.contracts)
            local phase = if data.phase == 1 then "Tail" elseif data.phase == 2 then "Escape" else "Idle"
            info(
                phase
                    .. (if data.phase ~= 0 then "   " .. data.seconds .. "s" else "")
                    .. "   /   Drops "
                    .. data.bundles
            )
            info(if data.portrait == 1 then "Portrait on" else "Portrait off")
            if data.receipt then
                link("ATM receipt", "receipt")
            end
        else
            info(if self.intelUntil then "Checking link..." else "vcOS offline")
        end
        action("Refresh", function()
            self:requestIntel()
        end)
        action("Back", back)
    elseif page == "receipt" then
        self.app.subtitle = "Last ATM"
        local data = self.intel
        local receipt = data and data.receipt
        if receipt then
            info(string.format("Paid  $%d / $%d", receipt.paid, receipt.total))
            info(string.format("Props matched   %d/3", receipt.matched))
            info("Unconfirmed   " .. receipt.uncertain)
            info(
                if data.bundles > 0
                    then string.format("%d left   /   %ds", data.bundles, receipt.seconds)
                    else "Collection closed"
            )
        else
            info(
                if self.intelUntil
                    then "Checking link..."
                    elseif data then "No ATM receipt"
                    else "vcOS offline"
            )
        end
        action("Refresh", function()
            self:requestIntel(true)
        end)
        action("Back", back)
    elseif page == "tools" then
        self.app.subtitle = "Services"
        action("Health + armour", function()
            self.api.command({ cmd = "matcha_full" })
        end)
        action("Fill fuel tank", function()
            self.api.command({ cmd = "ricer_fuel" })
        end)
        action("Right vehicle", function()
            self.api.command({ cmd = "ricer_flip" })
        end)
        link("Weather + clock", "city")
        link("Fleeca balances", "balances")
        action("Back", back)
    elseif page == "city" then
        self.app.subtitle = "Enki"
        local weather = 1
        local readOK, hour = H.get_clock()
        local hourIndex = if readOK and number(hour) then math.clamp(math.floor(hour), 0, 23) + 1 else 13
        -- Browsing or backing out must not change either game setting.
        choice("Sky", { "Dynamic", "Clear", "Rain", "Thunder", "Fog", "Snow" }, weather, function(i)
            weather = i
        end)
        action("Apply weather", function()
            self.api.command({ cmd = "enki_weather", weather = WEATHER[weather] })
        end)
        choice("Time", HOURS, hourIndex, function(i)
            hourIndex = i
        end)
        action("Set hour", function()
            self.api.command({ cmd = "enki_clock", hour = hourIndex - 1 })
        end)
        action("Back", back)
    elseif page == "balances" then
        self.app.subtitle = "Fleeca   /   View only"
        local balances = self.api.balances()
        local function balance(label, value)
            local amount = if number(value) and value >= 0 then string.format("$%d", value) else "Offline"
            info(label .. "   " .. amount)
        end
        balance("Wallet", balances.wallet)
        balance("Bank", balances.bank)
        balance("Stash", balances.stash)
        link("Refresh", "balances")
        action("Back", back)
    elseif page == "rush" then
        self.app.subtitle = "Dispatch"
        if self.run then
            info(
                if self.run.route
                    then "Gate " .. self.run.index .. " of " .. #self.run.course.points
                    elseif self.run.heat then "Stay above 45 km/h"
                    else "Reach your map pin"
            )
            action("Cancel run", function()
                self:finish("Run cancelled")
                self:show("main")
            end)
        else
            info("Pin a stop 250m to 8km")
            action("Courier", function()
                self:start(false)
            end, "Cash")
            info("Wanted? Drive to escape")
            action("Air support", function()
                self:start(true)
            end, "Heat")
            link("Street circuit", "course")
        end
        action("Back", back)
    elseif page == "track" then
        self.app.subtitle = "Street circuit   /   Track map"
    elseif page == "course" or page == "course_confirm" then
        self.routes:menu(page, action, info, choice, back)
    elseif page == "garage" then
        self.app.subtitle = "Garage   /   Model copies"
        table.insert(rows, {
            kind = "choice",
            label = "Slot",
            choices = { "1", "2", "3" },
            value = self.slot,
            on_change = function(n)
                self.slot = n
                self:show("garage")
            end,
        })
        local hash = self.slots[self.slot]
        info(if hash == "" then "Empty" else "Model  " .. string.sub(hash, -8))
        action(if hash == "" then "Save current car" else "Replace saved car", function()
            if hash == "" then
                self:saveCar()
            else
                self:show("replace")
            end
        end)
        if hash ~= "" then
            action("Deliver a copy", function()
                self:recall()
            end)
        end
        action("Back", back)
    elseif page == "replace" then
        self.app.subtitle = "Replace slot " .. self.slot .. "?"
        action("Keep saved car", function()
            self:show("garage")
        end)
        action("Overwrite model", function()
            self:saveCar()
        end)
    elseif page == "scanner" then
        self.app.subtitle = "vcOS   /   Live filters"
        for i, label in ipairs(FILTERS) do
            action(label, function()
                self.filter = i - 1
                self.api.filter(self.filter)
                self:show("main")
            end, if self.filter == i - 1 then "ON" else nil)
        end
        link("Range + size", "tune")
        action("Street status", function()
            self:requestIntel()
        end)
        action("Back", back)
    elseif page == "tune" then
        self.app.subtitle = "vcOS   /   Display"
        local radius = math.clamp(read("vcos_scan_radius", 14), 6, 30)
        local scale = math.clamp(math.round(read("vcos_ui_scale", 100) / 5) * 5, 70, 145)
        choice("Range", RADII, radius - 5, function(i)
            radius = i + 5
        end)
        choice("Scale", SCALES, (scale - 70) / 5 + 1, function(i)
            scale = 70 + (i - 1) * 5
        end)
        action("Apply", function()
            self.api.command({ cmd = "vcos_cfg", radius = radius, ui_scale = scale })
            self:back()
        end)
        action("Back", back)
    end
    self.app.selected = 1
    self.app:set_rows(rows)
end

function Play:saveCar()
    local _, veh = driver()
    if not veh then
        self:notify("Take the driver seat first")
        return
    end
    local ok, m = pcall(vise.native.call, "ENTITY::GET_ENTITY_MODEL", "h->u64", veh)
    if not ok or not valid_model(m) then
        self:notify("Vehicle model unavailable")
        return
    end
    self.slots[self.slot] = m
    write("play_car_" .. self.slot, m)
    self:notify("Saved vehicle model in slot " .. self.slot)
    self:show("garage")
end

function Play:recall()
    if self.run or self.cooldown > self.age then
        self:notify("Dispatch busy")
        return
    end
    local m = self.slots[self.slot]
    if not valid_model(m) then
        self:notify("Model unavailable")
        return
    end
    if self.api.deliver("Garage " .. self.slot, m) then
        self.cooldown = self.age + 10
        self:close()
    end
end

-- Pin the route upfront. Repositioning the waypoint mid-run cannot move the finish.
function Play:start(heat)
    if self.run then
        return
    end
    local ped, veh = driver()
    if not ped then
        self:notify("Take the driver seat first")
        return
    end
    local ok, x, y = H.entity_coords(veh, true)
    if not ok or not number(x) or not number(y) then
        self:notify("GPS offline")
        return
    end
    local r = {
        ped = ped,
        veh = veh,
        heat = heat,
        elapsed = 0,
        streak = 0,
        x = x,
        y = y,
        range = 0,
        limit = 45,
        grace = 0,
    }
    if heat then
        local readOK, stars = H.get_wanted_level(ped)
        if not readOK or stars < 1 then
            self:notify("Air support requires an active chase")
            return
        end
    else
        local pinned, tx, ty = H.get_waypoint_coords()
        if not pinned or not number(tx) or not number(ty) then
            self:notify("Set a waypoint on your map")
            return
        end
        r.range = distance(x, y, tx, ty)
        if r.range < 250 or r.range > 8000 then
            self:notify("Pin a stop 250m to 8km away")
            return
        end
        r.tx, r.ty = tx, ty
        r.limit = 30 + r.range / 12
        r.reward = math.floor(100 + r.range * 0.32)
        r.left = r.range
        local healthy, health = H.get_vehicle_engine_health(veh)
        r.health = if healthy and number(health) then health else nil
        r.clean = r.health ~= nil
    end
    self.run = r
    self:close()
    self:notify(
        if heat
            then "Keep 45 km/h for 15s to lose the heat"
            else "Deliver in this vehicle   /   Clean bonus +25%"
    )
end

function Play:finish(msg)
    self.routes:unmark()
    self.run = nil
    self:notify(msg)
    if self.app.visible and self.page == "rush" then
        self:show("rush")
    end
end

function Play:tickRun(dt)
    local r = self.run
    if not r then
        return
    end
    r.elapsed += dt
    if r.elapsed >= r.limit then
        self:finish("Dispatch timed out")
        return
    end
    local ped, veh = driver()
    if not ped then
        if r.route then
            self:finish("Race ended   /   Driver left")
            return
        end
        r.grace += dt
        r.streak, r.travel = 0, 0
        if r.grace > 5 then
            self:finish("Vehicle abandoned")
        end
        return
    end
    if veh ~= r.veh or r.ped ~= ped then
        self:finish("Vehicle or driver changed")
        return
    end
    local got, x, y, z = H.entity_coords(veh, true)
    if not got or not number(x) or not number(y) or (r.route and not number(z)) then
        self:finish("GPS offline")
        return
    end
    local step = distance(x, y, r.x, r.y)
    if step > math.max(45, dt * 150) then
        self:finish("Route interrupted")
        return
    end
    r.grace, r.x, r.y = 0, x, y
    if r.route then
        r.z = z
        self.routes:tick(r, dt)
        return
    end
    if r.heat then
        local ok, stars = H.get_wanted_level(ped)
        if not ok or stars < 1 then
            self:finish("Chase over")
            return
        end
        local readOK, speed = pcall(vise.native.call, "ENTITY::GET_ENTITY_SPEED", "h->f32", veh)
        if readOK and number(speed) and speed >= 12.5 then
            r.streak += dt
            r.travel = (r.travel or 0) + step
        else
            r.streak, r.travel = 0, 0
        end
        -- Require world movement as well as engine speed. Spinning in place
        -- or hanging in the air must not complete a chase.
        if r.streak >= 15 and r.travel < 150 then
            r.streak, r.travel = 0, 0
        end
        if r.streak >= 15 then
            self.run = nil
            local cleared = H.clear_wanted_level(ped)
            self:finish(if cleared then "Air support   /   Heat cleared" else "Air support unavailable")
        end
        return
    end
    r.left = distance(x, y, r.tx, r.ty)
    if r.clean then
        local ok, health = H.get_vehicle_engine_health(veh)
        r.clean = ok and number(health) and health >= r.health - 0.001
    end
    if r.left > 22 then
        return
    end
    self.run = nil
    local award = math.floor(r.reward * (if r.clean then 1.25 else 1))
    local paid = self.api.pay(award)
    self.wins += 1
    write("play_dispatch_wins", self.wins)
    self:finish(
        if paid > 0
            then string.format("Delivered   /   +$%d%s", paid, if r.clean then "   /   Clean" else "")
            else "Delivered   /   Wallet credit unavailable"
    )
end

-- Original one-button phone arcade game. As the streak grows, the needle
-- accelerates and the scoring window narrows. No native rewards or cost.
function Play:arcadeStart()
    self.page = "arcade"
    self.app.subtitle = "Pulse   /   Tap the green"
    self.arcade = { phase = 0, target = 0.62, radius = 0.15, score = 0, combo = 0, lives = 3, remaining = 3 }
end

function Play:arcadeTick(dt)
    local g = self.arcade
    if pressed("B", "BACKSPACE") then
        self:back()
        return
    end
    if g.lives <= 0 then
        if pressed("A", "ENTER") then
            self:arcadeStart()
        end
        return
    end
    g.phase = (g.phase + dt * (0.88 + math.min(g.combo, 12) * 0.083)) % 2
    g.remaining -= dt
    if not pressed("A", "ENTER") and g.remaining > 0 then
        return
    end
    local offset = math.abs(1 - math.abs(g.phase - 1) - g.target)
    if g.remaining > 0 and offset <= g.radius then
        g.combo += 1
        g.score += if offset <= g.radius / 3 then 3 else 1
        g.radius = math.max(0.065, g.radius - 0.008)
        if g.score > self.best then
            self.best = g.score
            write("play_arcade_best", self.best)
        end
    else
        g.combo = 0
        g.lives -= 1
    end
    g.phase, g.remaining = 0, 3
    g.target = 0.26 + ((g.target * 3.71 + 0.23) % 0.53)
end

function Play:tick(dt)
    self.age += dt
    self:register()
    local p = vise.gameui and vise.gameui.phone
    local open = false
    if p and type(p.is_open) == "function" then
        local ok, up = pcall(p.is_open)
        open = ok and up == true
    end
    if not vise.native.available() then
        self:close()
        if self.run then
            self.routes:cleanup()
        end
        self.run = nil
        return
    end
    self.routes.blips:tick()
    local _, paused = pcall(vise.native.call, "MISC::_GET_PAUSE_STATE_FLAGS", "->b")
    self.paused = paused == true
    if self.paused then
        self:close()
        return
    end
    if self.run or self.app.visible then
        local ped = H.player_ped()
        local dead = false
        if ped then
            local ok, value = pcall(vise.native.call, "ENTITY::IS_ENTITY_DEAD", "h->b", ped)
            dead = ok and value == true
        end
        if not ped or dead or H.is_player_switch_in_progress() then
            self:close()
            if self.run then
                self:finish("Dispatch interrupted")
            end
            return
        end
    end
    self:tickRun(dt)
    if not open and self.app.visible and self.age >= self.ignoreUntil then
        self:close()
        return
    end
    if
        open
        and not self.app.visible
        and (
            (vise.input.is_down("SHIFT") and vise.input.just_pressed("G"))
            or (vise.input.pad_is_down("LB") and vise.input.pad_just_pressed("DPAD_DOWN"))
        )
    then
        self:open()
    end
    if not self.app.visible then
        return
    end
    if not self:claim() then
        self:close()
        return
    end
    -- Consume only phone navigation, and only while Play owns the focused screen.
    for _, key in ipairs({ "UP", "DOWN", "LEFT", "RIGHT", "SELECT", "CANCEL" }) do
        local hash = vise.joaat("INPUT_CELLPHONE_" .. key)
        pcall(vise.native.call, "PAD::DISABLE_CONTROL_ACTION", "i32,u32,b->", 0, hash, true)
        pcall(vise.native.call, "PAD::DISABLE_CONTROL_ACTION", "i32,u32,b->", 2, hash, true)
    end
    if self.age < self.ignoreUntil then
        return
    end
    self:updateIntel()
    if self.page == "track" then
        self.routes:mapInput()
    elseif self.night then
        local result = self.night:input(dt)
        if self.night.phase == "over" then
            self:saveScore()
        end
        if result == "exit" then
            self:back()
        elseif result == "retry" then
            self:nightStart()
        end
    elseif self.arcade then
        self:arcadeTick(dt)
    else
        self.app:handle_input()
    end
end

function Play:draw()
    if self.paused or not (self.app.visible or self.run or self.age < self.untilTime) then
        return
    end
    local ui = vise.ui
    local w, h = ui.viewport_size()
    if w < 80 or h < 60 then
        return
    end
    local function banner(y, s)
        local width = math.min(425, w - 24)
        ui.draw_rect((w - width) / 2, y, width, 30, 0.06, 0.09, 0.16, 0.94, 4)
        ui.draw_rect((w - width) / 2, y, 3, 30, 0.39, 0.96, 0.72, 1, 0)
        ui.draw_text((w - width) / 2 + 13, y + 6, s, 0.95, 0.98, 1, 1)
    end
    local r = self.run
    if r and r.route then
        self.routes:draw(r, w, h, banner)
    elseif r then
        local status = if r.grace > 0
            then "Return to your car"
            elseif r.heat then string.format("45 km/h   /   %.1fs of 15s", r.streak)
            else string.format(
                "%dm   /   $%d%s",
                math.ceil(r.left),
                r.reward,
                if r.clean then " +25%" else ""
            )
        banner(40, string.format("DISPATCH    %ds    /    %s", math.ceil(r.limit - r.elapsed), status))
    end
    if self.age < self.untilTime then
        banner(78, self.lastMessage)
    end
    if not self.app.visible then
        return
    end
    if self.page == "track" then
        self.app:draw(function(x, y, width, height)
            self.routes:drawMap(x, y, width, height)
        end)
        return
    end
    if self.night then
        self.app:draw(function(x, y, width, height)
            self.night:draw(x, y, width, height)
        end)
        return
    end
    local g = self.arcade
    if not g then
        self.app:draw()
        return
    end
    self.app:draw(function(x, y, width, height)
        local cy = y + math.floor(height / 2)
        ui.draw_text(x + 6, y + 4, "Score  " .. g.score .. "    Best  " .. self.best, 0.94, 0.96, 1, 1)
        ui.draw_text(x + 6, y + 25, "Lives  " .. g.lives .. "    Streak  " .. g.combo, 0.42, 0.96, 0.75, 1)
        if g.lives <= 0 then
            ui.draw_text(x + 6, cy, "A / Enter to retry", 1, 0.76, 0.4, 1)
            return
        end
        local span = width - 16
        ui.draw_rect(x + 8, cy, span, 34, 0.12, 0.19, 0.3, 1, 6)
        ui.draw_rect(
            x + 8 + span * (g.target - g.radius),
            cy,
            span * g.radius * 2,
            34,
            0.08,
            0.65,
            0.49,
            1,
            4
        )
        ui.draw_rect(x + 8 + span * g.target - 2, cy, 4, 34, 0.58, 1, 0.76, 1, 0)
        ui.draw_rect(x + 6 + span * (1 - math.abs(g.phase - 1)), cy - 5, 4, 44, 1, 1, 1, 1, 2)
        ui.draw_rect(x + 8, cy + 50, span * g.remaining / 3, 3, 1, 0.72, 0.30, 1, 1)
        ui.draw_text(x + 8, cy + 66, "A / Enter   +1   +3", 0.9, 0.94, 1, 1)
    end)
end

function Play:unload()
    self.routes:cleanup()
    self:close()
    self.run = nil
    if self.tile then
        pcall(UI.phone.remove, "app", self.tile)
        self.tile = nil
    end
end

return Play
