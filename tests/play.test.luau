local T = require("vise_test")
local Play = require("fruitbowl_play")
local pay, deliveries
local function make(keepProgress)
    T.wait(0) -- Give each scenario its own VISE tick and logging budget.
    T.reset()
    -- T.reset retains the test VM's storage. Only persistence checks reuse it.
    if not keepProgress then
        for i = 1, 3 do
            vise.storage.set("play_car_" .. i, "")
        end
        vise.storage.set("play_arcade_best", 0)
        vise.storage.set("play_dispatch_wins", 0)
        vise.storage.set("vcos_scan_radius", 14)
        vise.storage.set("vcos_ui_scale", 100)
    end
    pay, deliveries = 0, 0
    T.fake("PLAYER::PLAYER_PED_ID", "h", 1)
    T.fake("PED::GET_VEHICLE_PED_IS_USING", "h", 2)
    T.fake("VEHICLE::GET_PED_IN_VEHICLE_SEAT", "h", 1)
    T.fake("ENTITY::DOES_ENTITY_EXIST", "b", true)
    T.fake("ENTITY::GET_ENTITY_COORDS", "v3", 500, 300, 10)
    T.fake("VEHICLE::GET_VEHICLE_ENGINE_HEALTH", "f32", 1)
    T.fake("MAP::IS_WAYPOINT_ACTIVE", "b", true)
    T.fake("MAP::_GET_WAYPOINT_COORDS", "v3", 800, 300, 0)
    return Play.new({
        pay = function(n)
            pay += n
            return n
        end,
        deliver = function(_name, m)
            deliveries += 1
            return true
        end,
        filter = function() end,
        repair = function() end,
    })
end
local function drive(app)
    for i = 1, 10 do
        T.fake("ENTITY::GET_ENTITY_COORDS", "v3", 500 + i * 30, 300, 10)
        app:tickRun(0.25)
    end
end

T.test("a clean delivery to the original pin pays once even after moving it", function()
    local app = make()
    app:open()
    app:start(false)
    T.truthy(app.run)
    T.fake("MAP::_GET_WAYPOINT_COORDS", "v3", 510, 300, 0)
    drive(app)
    T.equal(pay, 245)
    T.equal(app.run, nil)
    app:tickRun(1)
    T.equal(pay, 245)
end)

T.test("damage loses the clean bonus even after repair", function()
    local app = make()
    app:start(false)
    T.fake("VEHICLE::GET_VEHICLE_ENGINE_HEALTH", "f32", 0.2)
    app:tickRun(1)
    T.fake("VEHICLE::GET_VEHICLE_ENGINE_HEALTH", "f32", 1)
    drive(app)
    T.equal(pay, 196)
end)

T.test("rejects passengers, short routes, vehicle changes, jumps and timeouts", function()
    local app = make()
    T.fake("VEHICLE::GET_PED_IN_VEHICLE_SEAT", "h", 9)
    app:start(false)
    T.equal(app.run, nil)
    T.fake("VEHICLE::GET_PED_IN_VEHICLE_SEAT", "h", 1)
    T.fake("MAP::_GET_WAYPOINT_COORDS", "v3", 510, 300, 10)
    app:start(false)
    T.equal(app.run, nil)
    T.fake("MAP::_GET_WAYPOINT_COORDS", "v3", 800, 300, 10)
    app:start(false)
    T.fake("PED::GET_VEHICLE_PED_IS_USING", "h", 5)
    app:tickRun(0.05)
    T.equal(app.run, nil)
    app:start(false)
    T.fake("ENTITY::GET_ENTITY_COORDS", "v3", 800, 300, 10)
    app:tickRun(0.05)
    T.equal(app.run, nil)
    T.fake("ENTITY::GET_ENTITY_COORDS", "v3", 500, 300, 10)
    app:start(false)
    T.truthy(app.run)
    app:tickRun(80)
    T.equal(app.run, nil)
    T.equal(pay, 0)
end)

T.test("services forward the selected action without changing city settings while browsing", function()
    local app = make()
    local sent = {}
    app.api.command = function(q)
        table.insert(sent, q)
    end
    T.fake("CLOCK::GET_CLOCK_HOURS", "i32", 23)
    T.fake("CLOCK::GET_CLOCK_MINUTES", "i32", 47)
    app:open()
    app:show("tools")
    for index, key in ipairs({ "matcha_full", "ricer_fuel", "ricer_flip" }) do
        app.app.selected = index
        app.app:activate_selected()
        T.equal(sent[index].cmd, key)
    end
    app.app.selected = 4
    app.app:activate_selected()
    T.equal(app.page, "city")
    app.app:adjust_selected(1)
    app.app.selected = 3
    app.app:adjust_selected(1)
    T.equal(#sent, 3)
    app.app.selected = 2
    app.app:activate_selected()
    T.equal(sent[4].cmd, "enki_weather")
    T.equal(sent[4].weather, "CLEAR")
    app.app.selected = 4
    app.app:activate_selected()
    T.equal(sent[5].cmd, "enki_clock")
    T.equal(sent[5].hour, 0)
    app:back()
    T.equal(app.page, "tools")
    app:back()
    T.equal(app.page, "main")
end)

T.test("balances are snapshots that refresh on demand and tolerate missing buckets", function()
    local app = make()
    local n = 0
    app.api.balances = function()
        n += 1
        return { wallet = n * 100, stash = 0 }
    end
    app:open()
    app:show("balances")
    T.equal(app.app.rows[1].label, "Wallet   $100")
    T.equal(app.app.rows[2].label, "Bank   Offline")
    T.equal(app.app.rows[3].label, "Stash   $0")
    T.equal(n, 1)
    T.equal(app.app.selected, 4)
    app.app:activate_selected()
    T.equal(app.app.rows[1].label, "Wallet   $200")
    T.equal(n, 2)
    app:back()
    T.equal(app.page, "tools")
end)

T.test("range and size apply together, and Back cancels unsaved choices", function()
    local app = make()
    local sent = {}
    app.api.command = function(q)
        table.insert(sent, q)
    end
    app:open()
    app:show("tune")
    app.app:adjust_selected(-1)
    app:back()
    T.equal(app.page, "scanner")
    T.equal(#sent, 0)
    app:show("tune")
    local rangeBefore = app.app.rows[1].value
    local scaleBefore = app.app.rows[2].value
    app.app:adjust_selected(1)
    app.app.selected = 2
    app.app:adjust_selected(1)
    app.app.selected = 3
    app.app:activate_selected()
    T.equal(#sent, 1)
    T.equal(sent[1].cmd, "vcos_cfg")
    T.equal(sent[1].radius, 6 + rangeBefore % 25)
    T.equal(sent[1].ui_scale, 70 + (scaleBefore % 16) * 5)
    T.equal(app.page, "scanner")
end)

T.test("garage requires explicit confirmation before replacing a model", function()
    local app = make()
    T.fake("ENTITY::GET_ENTITY_MODEL", "u64", 101)
    T.fake("STREAMING::IS_MODEL_A_VEHICLE", "b", true)
    app:open()
    app:show("garage")
    app.app:adjust_selected(1)
    T.equal(app.slot, 2)
    app:saveCar()
    local old = app.slots[2]
    T.fake("ENTITY::GET_ENTITY_MODEL", "u64", 102)
    app.app.selected = 3
    app.app:activate_selected()
    T.equal(app.page, "replace")
    T.equal(app.app.selected, 1)
    app.app:activate_selected()
    T.equal(app.slots[2], old)
    app.app.selected = 3
    app.app:activate_selected()
    app.app.selected = 2
    app.app:activate_selected()
    T.truthy(old ~= app.slots[2])
    T.equal(make(true).slots[2], app.slots[2])
end)

T.test("dispatch freezes while paused and cancels on death or a lost player", function()
    local app = make()
    app:start(false)
    T.fake("MISC::_GET_PAUSE_STATE_FLAGS", "b", true)
    app:tick(0.1)
    T.equal(app.run.elapsed, 0)
    T.fake("MISC::_GET_PAUSE_STATE_FLAGS", "b", false)
    T.fake("ENTITY::IS_ENTITY_DEAD", "b", true)
    app:tick(0.1)
    T.equal(app.run, nil)
    app = make()
    app:start(false)
    T.fake("PLAYER::PLAYER_PED_ID", "h", 0)
    app:tick(0.1)
    T.equal(app.run, nil)
    T.equal(pay, 0)
end)

T.test("leaving the vehicle cannot extend the timer or move the destination", function()
    local app = make()
    app:start(false)
    T.fake("PED::GET_VEHICLE_PED_IS_USING", "h", 0)
    app:tickRun(4.9)
    T.equal(app.run.elapsed, 4.9)
    T.fake("PED::GET_VEHICLE_PED_IS_USING", "h", 2)
    T.fake("ENTITY::GET_ENTITY_COORDS", "v3", 800, 300, 0)
    app:tickRun(0.1)
    T.equal(app.run, nil)
    T.equal(pay, 0)
end)

T.test("Pulse awards central hits and persists a high score", function()
    local app = make()
    app:open()
    app:arcadeStart()
    app.arcade.phase = app.arcade.target
    T.hold("ENTER")
    T.wait(0)
    app:arcadeTick(0)
    T.release("ENTER")
    T.equal(app.arcade.score, 3)
    T.equal(app.arcade.combo, 1)
    T.truthy(app.arcade.radius < 0.15)
    T.equal(make(true).best, 3)
end)

T.test("air support requires a chase and an uninterrupted 15-second streak", function()
    local app = make()
    app:start(true)
    T.equal(app.run, nil)
    T.fake("PLAYER::GET_PLAYER_WANTED_LEVEL", "i32", 2)
    app:start(true)
    T.fake("ENTITY::GET_ENTITY_SPEED", "f32", 15)
    for _ = 1, 12 do
        app:tickRun(1)
    end
    T.fake("ENTITY::GET_ENTITY_SPEED", "f32", 10)
    app:tickRun(1)
    T.equal(app.run.streak, 0)
    T.fake("ENTITY::GET_ENTITY_SPEED", "f32", 15)
    for _ = 1, 15 do
        app:tickRun(1)
    end
    T.assert_not_called("PLAYER::CLEAR_PLAYER_WANTED_LEVEL")
    for i = 1, 14 do
        T.fake("ENTITY::GET_ENTITY_COORDS", "v3", 500 + 15 * i, 300, 10)
        app:tickRun(1)
    end
    T.assert_not_called("PLAYER::CLEAR_PLAYER_WANTED_LEVEL")
    app:tickRun(1)
    T.assert_called("PLAYER::CLEAR_PLAYER_WANTED_LEVEL", 1)
    T.equal(app.run, nil)
    T.equal(pay, 0)
end)

T.test("garage round trips a model and rate limits copies", function()
    local app = make()
    T.fake("ENTITY::GET_ENTITY_MODEL", "u64", 42)
    T.fake("STREAMING::IS_MODEL_A_VEHICLE", "b", true)
    app:saveCar()
    local again = make(true)
    T.equal(again.slots[1], app.slots[1])
    T.fake("STREAMING::IS_MODEL_A_VEHICLE", "b", true)
    again:recall()
    again:recall()
    T.equal(deliveries, 1)
    again.age = 11
    T.fake("STREAMING::IS_MODEL_A_VEHICLE", "b", false)
    again:recall()
    T.equal(deliveries, 1)
end)

T.test("arcade has three lives, restart and a safe back route", function()
    local app = make()
    app:open()
    app:arcadeStart()
    for _ = 1, 3 do
        app:arcadeTick(3)
    end
    T.equal(app.arcade.lives, 0)
    app:arcadeStart()
    T.equal(app.arcade.lives, 3)
    app:back()
    T.equal(app.page, "games")
    app:back()
    T.equal(app.page, "main")
    T.equal(app.arcade, nil)
    app:back()
    T.equal(app.app.visible, false)
    T.equal(pay, 0)
end)
