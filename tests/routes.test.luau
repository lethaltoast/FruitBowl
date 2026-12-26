local T = require("vise_test")
local Play = require("fruitbowl_play")
local total, bookings = 0, 0
local function api()
    return {
        pay = function(amount)
            total += amount
            bookings += 1
            return amount
        end,
    }
end
local function move(x, y)
    T.fake("ENTITY::GET_ENTITY_COORDS", "v3", x, y or 100, 10)
end
local function pin(x, y)
    T.fake("MAP::IS_WAYPOINT_ACTIVE", "b", true)
    T.fake("MAP::_GET_WAYPOINT_COORDS", "v3", x, y or 100, 10)
end
local function setup()
    T.wait(0) -- Give each scenario its own VISE tick and logging budget.
    T.reset()
    for i = 1, 3 do
        vise.storage.set("play_course_" .. i, nil)
    end
    total, bookings = 0, 0
    T.fake("PLAYER::PLAYER_PED_ID", "h", 1)
    T.fake("ENTITY::DOES_ENTITY_EXIST", "b", true)
    T.fake("PED::GET_VEHICLE_PED_IS_USING", "h", 2)
    T.fake("VEHICLE::GET_PED_IN_VEHICLE_SEAT", "h", 1)
    T.fake("ENTITY::GET_ENTITY_SPEED", "f32", 0)
    T.fake("ENTITY::GET_ENTITY_HEADING", "f32", 0)
    T.fake_seq("MAP::BLIP_ADD_FOR_COORDS", "i32", { 301, 302, 303, 304, 305, 306 })
    T.fake_out_buf("MAP::REMOVE_BLIP", 1, "i32", 0)
    move(100)
    return Play.new(api())
end

local function course(app)
    app:open()
    app:show("course")
    local r = app.routes
    r:edit("here")
    pin(400)
    r:edit("pin")
    pin(700)
    r:edit("pin")
    r:begin()
    T.truthy(app.run and app.run.route, app.lastMessage)
    T.equal(app.app.visible, false)
end

local function ticks(app, count)
    for _ = 1, count do
        app:tickRun(0.1)
    end
end
local function launch(app)
    ticks(app, 31)
    T.equal(app.run.index, 2)
end
local function drive(app, step)
    for x = 100 + step, 700, step do
        move(x)
        ticks(app, 1)
    end
end

T.test("Street circuit preserves the personal pin, records splits, and books exactly once", function()
    local app = setup()
    course(app)
    T.equal(app.run.course.total, 600)
    pin(915)
    launch(app)
    drive(app, 10)
    T.equal(app.run, nil)
    T.equal(total, 375)
    T.equal(bookings, 1)
    ticks(app, 8)
    T.equal(bookings, 1)
    T.assert_called("MAP::BLIP_ADD_FOR_COORDS", 3)
    T.assert_called("MAP::REMOVE_BLIP", 3)
    T.assert_not_called("MAP::CLEAR_GPS_PLAYER_WAYPOINT")
    T.assert_not_called("MAP::SET_WAYPOINT_OFF")
    T.assert_not_called("HUD::_SET_NEW_WAYPOINT_AT_COORD")
    local copy = Play.new(api()).routes.slots[1]
    T.equal(#copy.splits, 2)
    T.equal(copy.finishes, 1)
    T.equal(copy.points[3].x, 700)
    T.truthy(copy.splits[1] < copy.splits[2])
end)

T.test("three-second start requires a stopped car and every gate in order", function()
    local app = setup()
    course(app)
    ticks(app, 20)
    T.fake("ENTITY::GET_ENTITY_SPEED", "f32", 5)
    ticks(app, 40)
    T.equal(app.run.index, 1)
    T.equal(app.run.ready, 0)
    T.fake("ENTITY::GET_ENTITY_SPEED", "f32", 0)
    launch(app)
    for y = 110, 180, 10 do
        move(100, y)
        ticks(app, 1)
    end
    for x = 110, 700, 10 do
        move(x, 180)
        ticks(app, 1)
    end
    for y = 170, 100, -10 do
        move(700, y)
        ticks(app, 1)
    end
    T.equal(app.run.index, 2)
    T.equal(total, 0)
    app:finish("Cancel")
    T.equal(app.routes.mark, nil)
    T.assert_called("MAP::REMOVE_BLIP", 2)
end)

T.test("records only improve and editing a completed course requires confirmation", function()
    local app = setup()
    course(app)
    launch(app)
    drive(app, 10)
    local r = app.routes
    local record = r.slots[1].splits[2]
    move(100)
    r:begin()
    launch(app)
    drive(app, 5)
    T.equal(r.slots[1].splits[2], record)
    T.equal(r.slots[1].finishes, 2)
    app:open()
    app:show("course")
    r:edit("undo")
    T.equal(app.page, "course_confirm")
    app.app:activate_selected()
    T.equal(app.page, "course")
    T.equal(r.slots[1].splits[2], record)
    r:edit("undo")
    app.app.selected = 3
    app.app:activate_selected()
    T.equal(#r.slots[1].points, 2)
    T.equal(#r.slots[1].splits, 0)
    T.equal(Play.new(api()).routes.slots[1].finishes, 0)
end)

T.test("course checks bad pins, short and excessive legs, maximum size and destructive edits", function()
    local app = setup()
    app:open()
    app:show("course")
    local r = app.routes
    r:edit("pin")
    T.equal(#r.slots[1].points, 0)
    r:edit("here")
    for _, x in ipairs({ 150, 5000, 50000 }) do
        pin(x)
        r:edit("pin")
    end
    T.equal(#r.slots[1].points, 1)
    for x = 300, 1300, 200 do
        pin(x)
        r:edit("pin")
    end
    T.equal(#r.slots[1].points, 6)
    T.wait(0)
    r:edit("clear")
    app:back()
    T.equal(#r.slots[1].points, 6)
    app.app:adjust_selected(1)
    T.equal(r.slot, 2)
    T.equal(#r.slots[2].points, 0)
    r:edit("here")
    pin(400)
    r:edit("pin")
    pin(400, 500)
    r:edit("pin")
    r:edit("close")
    T.equal(r.slots[2].total, 1200)
    T.equal(#r.slots[2].points, 4)
    T.equal(Play.new(api()).routes.slots[2].points[4].x, 100)
end)

T.test("passenger, abandonment, timeout, jumps, death and unload cannot leave a marker or pay", function()
    for _, mode in ipairs({ "passenger", "leave", "timer", "jump", "death", "unload", "shortcuts", "switch" }) do
        local app = setup()
        course(app)
        launch(app)
        if mode == "passenger" then
            T.fake("VEHICLE::GET_PED_IN_VEHICLE_SEAT", "h", 7)
        elseif mode == "leave" then
            T.fake("PED::GET_VEHICLE_PED_IS_USING", "h", 0)
        elseif mode == "timer" then
            app:tickRun(500)
        elseif mode == "jump" then
            move(400)
        elseif mode == "death" then
            T.fake("ENTITY::IS_ENTITY_DEAD", "b", true)
        elseif mode == "unload" then
            app:unload()
        elseif mode == "shortcuts" then
            for x = 130, 400, 30 do
                move(x)
                ticks(app, 1)
            end
        elseif mode == "switch" then
            T.fake("STREAMING::IS_PLAYER_SWITCH_IN_PROGRESS", "b", true)
        end
        app:tick(0.1)
        T.equal(app.run, nil, mode)
        T.equal(app.routes.mark, nil)
        T.equal(bookings, 0)
        T.assert_called("MAP::REMOVE_BLIP", 2)
    end
end)

T.test("a malformed save cannot supply rewards or invalid coordinates", function()
    setup()
    vise.storage.set("play_course_1", {
        v = 1,
        points = { { x = 100, y = 100, z = 0 }, { x = 101, y = 100, z = 0 } },
        total = 999999,
        splits = {
            1,
        },
    })
    vise.storage.set("play_course_2", {
        v = 1,
        points = { { x = 100, y = 100, z = 0 }, { x = 400, y = 100, z = 0 } },
        total = 999999,
        splits = {
            "bad",
        },
    })
    vise.storage.set(
        "play_course_3",
        { v = 1, points = { { x = 0, y = 0, z = 0 }, { x = 200, y = 100, z = 0 } } }
    )
    local r = Play.new(api()).routes
    T.equal(#r.slots[1].points, 0)
    T.equal(r.slots[2].total, 300)
    T.equal(#r.slots[2].splits, 0)
    T.equal(#r.slots[3].points, 0)
    T.equal(total, 0)
end)

local Pace = require("fruitbowl_pace")

T.test("the pace marker follows the fastest real line and a slower rematch preserves it", function()
    local app = setup()
    course(app)
    launch(app)
    drive(app, 10)
    local c = Play.new(api()).routes.slots[1]
    T.truthy(c.ghost)
    local last = c.splits[2]
    local x, y = Pace.at(c.ghost, last / 2)
    T.truthy(math.abs(x - 400) < 20)
    T.equal(y, 100)
    T.equal(Pace.at(c.ghost, -1), 100)
    T.equal(Pace.at(c.ghost, last + 1), 690)
    T.equal(c.ghost[#c.ghost][1], last)
    move(100)
    app.routes:begin()
    launch(app)
    drive(app, 5)
    local old = Play.new(api()).routes.slots[1]
    T.equal(old.ghost[#old.ghost][1], last)
    T.equal(old.finishes, 2)
    T.equal(bookings, 2)
    T.assert_not_called("VISE::_CREATE_VEHICLE")
end)

T.test("long time trials decimate samples, retain endpoints, and fit all three storage slots", function()
    local app = setup()
    local run = { x = 100, y = 100 }
    Pace.start(run)
    for tick = 1, 10290 do
        run.x = 100 + 12000 * tick / 10290
        run.elapsed = tick / 10
        Pace.record(run, tick == 10290)
        T.truthy(#run.trace <= 160)
        if tick % 200 == 0 then
            T.wait(0)
        end
    end
    T.truthy(run.interval > 250)
    local c = {
        v = 1,
        points = {
            { x = 100, y = 100, z = 5 },
            { x = 4100, y = 100, z = 5 },
            { x = 8100, y = 100, z = 5 },
            { x = 12100, y = 100, z = 5 },
        },
        splits = { 343000, 686000, 1029000 },
        finishes = 1,
    }
    c.ghost = Pace.load(run.trace, c)
    T.truthy(c.ghost)
    T.equal(c.ghost[1][1], 0)
    T.equal(c.ghost[#c.ghost][1], 1029000)
    T.truthy(#Pace.map(c).stroke <= 49)
    for i = 1, 3 do
        app.routes.slot = i
        local stored, withReplay = app.routes:save(c)
        T.truthy(stored and withReplay)
    end
    local copy = Play.new(api()).routes
    for i = 1, 3 do
        T.equal(#copy.slots[i].ghost, #c.ghost)
        T.equal(copy.slots[i].total, 12000)
    end
    T.equal(total, 0)
end)

T.test("corrupt, too long and missing replays cannot supply route coordinates, splits or cash", function()
    setup()
    local c = {
        v = 1,
        points = { { x = 100, y = 100, z = 5 }, { x = 700, y = 100, z = 5 } },
        splits = { 7000 },
        finishes = 2,
    }
    local start, finish = { 0, 100, 100 }, { 7000, 700, 100 }
    for _, trace in ipairs({
        { { 0, 0, 0 }, finish },
        { start, { 0, 200, 100 }, finish },
        { start, { 1, 500, 100 }, finish },
        { start, { 7000, 500, 100 } },
        { start, { "bad", 700, 100 } },
        { start, { 6999, 700, 100 } },
        { start, { 3500, 90000, 5 }, finish },
        { start, 1, finish },
        table.create(161, 0),
    }) do
        T.equal(Pace.load(trace, c), nil)
    end
    T.equal(Pace.load(nil, c), nil)
    c.ghost = { start, { 7000, 400, 100 } }
    vise.storage.set("play_course_1", c)
    local copy = Play.new(api()).routes.slots[1]
    T.equal(copy.ghost, nil)
    T.equal(copy.splits[1], 7000)
    T.equal(copy.total, 600)
    T.equal(bookings, 0)
end)

T.test("course preview cycles gates, saves the optional race map and launches from the phone", function()
    local app = setup()
    course(app)
    app:finish("Cancel")
    app:open()
    app:show("course")
    local function choose(name)
        for i, row in ipairs(app.app.rows) do
            if row.label == name then
                app.app.selected = i
                app.app:activate_selected()
                return
            end
        end
        T.fail("Missing " .. name)
    end
    app:setPaceMap(true)
    app:show("course")
    choose("Race map")
    T.equal(app.paceMap, false)
    T.equal(Play.new(api()).paceMap, false)
    choose("Track map")
    T.equal(app.page, "track")
    T.equal(app.routes.cursor, 1)
    local function key(k)
        T.hold(k)
        T.wait(0)
        app.routes:mapInput()
        T.release(k)
        T.wait(20)
    end
    key("LEFT")
    T.equal(app.routes.cursor, 3)
    key("RIGHT")
    T.equal(app.routes.cursor, 1)
    key("BACKSPACE")
    T.equal(app.page, "course")
    choose("Track map")
    key("ENTER")
    T.truthy(app.run and app.run.route)
    T.equal(app.app.visible, false)
    app:unload()
    T.equal(app.routes.mark, nil)
    T.equal(bookings, 0)
end)

local function moveFloor(x, z)
    T.fake("ENTITY::GET_ENTITY_COORDS", "v3", x, 100, z)
end

T.test("stacked roads cannot start or finish a race through a gate placed on another level", function()
    local app = setup()
    local r = app.routes
    r:edit("here")
    moveFloor(400, 22)
    r:edit("here")
    local copy = Play.new(api())
    moveFloor(100, 21)
    copy.routes:begin()
    ticks(copy, 32)
    T.equal(copy.run.index, 1, "started a race from the upper road")
    T.equal(copy.run.ready, 0)
    moveFloor(100, 10)
    launch(copy)
    for x = 110, 400, 10 do
        moveFloor(x, 10)
        ticks(copy, 1)
    end
    T.truthy(copy.run, "finished below the bridge")
    T.equal(copy.run.index, 2)
    T.equal(bookings, 0)
    T.equal(copy.run.bearing, "Above")
    moveFloor(400, 22)
    ticks(copy, 1)
    T.equal(copy.run, nil)
    T.equal(bookings, 1)
    T.assert_called("MAP::REMOVE_BLIP", 2)
end)

T.test("map pins and older saved courses keep their horizontal reach on stacked roads", function()
    local app = setup()
    vise.storage.set("play_course_1", {
        v = 1,
        points = { { x = 100, y = 100, z = 0 }, { x = 400, y = 100, z = 0 } },
        finishes = 0,
        splits = {},
    })
    app = Play.new(api())
    pin(700)
    app.routes:edit("pin")
    moveFloor(100, 40)
    app.routes:begin()
    launch(app)
    for x = 110, 700, 10 do
        moveFloor(x, 40)
        ticks(app, 1)
    end
    T.equal(app.run, nil)
    T.equal(bookings, 1)
end)

T.test("a closed loop inherits the start level and refuses to finish above it", function()
    local app = setup()
    local r = app.routes
    r:edit("here")
    pin(400)
    r:edit("pin")
    pin(700)
    r:edit("pin")
    r:edit("close")
    T.equal(#r.slots[1].points, 4)
    r:begin()
    launch(app)
    drive(app, 10)
    T.equal(app.run.index, 4)
    for x = 690, 100, -10 do
        moveFloor(x, 32)
        ticks(app, 1)
    end
    T.truthy(app.run)
    T.equal(app.run.bearing, "Below")
    T.equal(bookings, 0)
    move(100)
    ticks(app, 1)
    T.equal(bookings, 1)
end)
