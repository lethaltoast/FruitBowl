local T = require("vise_test")
local Game = require("fruitbowl_arcade")
local Play = require("fruitbowl_play")

T.test("ten thousand traffic waves each leave a lane open and place pickups only in safe lanes", function()
    local g = Game.new(0, 873)
    local pickup = 0
    for i = 1, 10000 do
        if i % 100 == 0 then
            T.wait(0)
        end
        g:spawn()
        local w = table.remove(g.waves)
        local open = 0
        for _, blocked in ipairs(w.blocked) do
            if not blocked then
                open += 1
            end
        end
        T.truthy(open >= 1 and open <= 2)
        if w.gem then
            T.equal(w.blocked[w.gem], false)
            pickup += 1
        end
    end
    T.equal(pickup, 3333)
end)

T.test("the fastest traffic is navigable without using a shield at multiple frame rates", function()
    for _, fps in ipairs({ 10, 30, 60, 120 }) do
        local g = Game.new(0, 712)
        g.sequence = 100
        g:step(0, 0, true)
        for tick = 1, 40 * fps do
            if tick % 100 == 0 then
                T.wait(0)
            end
            local steer = 0
            local w = g.waves[1]
            if w and w.blocked[g.lane] then
                local lane = table.find(w.blocked, false)
                steer = if lane < g.lane then -1 else 1
            end
            g:step(1 / fps, steer, false)
            T.truthy(#g.waves <= 2)
        end
        T.equal(g.lives, 3)
        T.truthy(g.score > 60)
    end
end)

T.test("a collision resolves once, a shield deflects and a pickup recharges", function()
    local g = Game.new(0, 1)
    g:step(0.1, 0, true)
    local function nextWave(shield, gem)
        g.next = 100
        g.waves =
            { { at = g.travel - 0.8, blocked = { true, not gem, false }, gem = if gem then 2 else nil } }
        g:step(0.1, 0, shield)
    end
    nextWave(false, false)
    T.equal(g.lives, 2)
    g:step(0.1, 0, false)
    T.equal(g.lives, 2)
    nextWave(true, false)
    T.equal(g.lives, 2)
    T.equal(g.score, 1)
    T.equal(g.charge, false)
    for _ = 1, 22 do
        g:step(0.1, 0, false)
    end
    nextWave(false, true)
    T.equal(g.score, 7)
    T.truthy(g.charge)
    nextWave(false, false)
    nextWave(false, false)
    T.equal(g.phase, "over")
    T.equal(g.lives, 0)
    local before = g.travel
    g:step(0.1, -1, false)
    T.equal(g.travel, before)
    T.equal(g.best, 7)
end)

T.test("Night Run handles controller and keyboard input and saves when the phone closes", function()
    T.reset()
    vise.storage.set("play_night_best", 0)
    local app = Play.new({})
    app:open()
    app.app.selected = 3
    app.app:activate_selected()
    T.equal(app.page, "games")
    app.app:activate_selected()
    T.equal(app.page, "night")
    local g = app.night
    T.pad_hold("A")
    T.wait(0)
    g:input(0.1)
    T.pad_release("A")
    T.wait(20)
    T.equal(g.phase, "driving")
    T.hold("LEFT")
    T.wait(0)
    g:input(0.1)
    T.release("LEFT")
    T.wait(20)
    T.equal(g.lane, 1)
    g:step(0.1, -1, false)
    T.equal(g.position, 1)
    g:cross({ blocked = { false, true, false }, gem = 1 })
    app:close()
    T.equal(app.night, nil)
    T.equal(Play.new({}).nightBest, 6)
    T.assert_not_called("VISE::_ADD_CASH")
end)

T.test("vcOS status requires a fresh request, expires and rejects malformed results", function()
    T.reset()
    local app = Play.new({})
    local sample = {
        version = 1,
        request = 1,
        xp = 315,
        points = 2,
        phase = 1,
        seconds = 41,
        bundles = 2,
        portrait = 0,
        contracts = 3,
    }
    app:open()
    app:receiveIntel(sample)
    T.equal(app.intel, nil)
    app:requestIntel()
    sample.points = 7
    app:receiveIntel(sample)
    T.equal(app.intel, nil)
    app.age += 2
    app:updateIntel()
    T.equal(app.app.rows[1].label, "vcOS offline")
    sample.points = 2
    app:receiveIntel(sample)
    T.equal(app.intel, nil)
    app:requestIntel()
    app:receiveIntel(sample)
    T.equal(app.intel, nil)
    sample.request = 2
    app:receiveIntel(sample)
    app:updateIntel()
    T.equal(app.app.rows[1].label, "315 XP   /   2 pts")
    T.equal(app.app.rows[3].label, "Tail   41s   /   Drops 2")
    app:back()
    T.equal(app.page, "scanner")
    T.equal(app.intel, nil)
end)

T.test("the ATM receipt can be opened and refreshed without booking a wallet transaction", function()
    T.reset()
    local app = Play.new({})
    app:open()
    app:requestIntel()
    local sample = {
        version = 1,
        request = 1,
        xp = 65,
        points = 0,
        phase = 0,
        seconds = 0,
        bundles = 2,
        portrait = 0,
        contracts = 0,
        atmTotal = 913,
        atmPaid = 304,
        atmMatched = 2,
        atmUncertain = 0,
        atmSeconds = 29,
    }
    app:receiveIntel(sample)
    app:updateIntel()
    T.equal(app.app.rows[app.app.selected].label, "ATM receipt")
    app.app:activate_selected()
    T.equal(app.page, "receipt")
    T.equal(app.app.rows[1].label, "Paid  $304 / $913")
    T.equal(app.app.rows[2].label, "Props matched   2/3")
    T.equal(app.app.rows[4].label, "2 left   /   29s")
    app.app:activate_selected()
    T.equal(app.page, "receipt")
    app:receiveIntel(sample)
    T.equal(app.intel, nil)
    sample.request = 2
    sample.bundles, sample.atmSeconds = 0, 0
    sample.atmPaid, sample.atmUncertain = 608, 1
    app:receiveIntel(sample)
    app:updateIntel()
    T.equal(app.app.rows[1].label, "Paid  $608 / $913")
    T.equal(app.app.rows[3].label, "Unconfirmed   1")
    T.equal(app.app.rows[4].label, "Collection closed")
    app:back()
    T.equal(app.page, "intel")
    app:back()
    T.equal(app.page, "scanner")
    T.equal(app.intel, nil)
    app:close()
    T.assert_not_called("VISE::_ADD_CASH")
    T.assert_not_called("VISE::_BANK_CREDIT")
    T.assert_not_called("VISE::_BANK_DEBIT")
end)

T.test(
    "older status replies and malformed optional receipt fields preserve basic vcOS information",
    function()
        T.reset()
        local app = Play.new({})
        app:open()
        for _, change in ipairs({
            {},
            { atmTotal = 4501 },
            { atmPaid = 9999 },
            { atmPaid = 2.5 },
            { bundles = 3 },
            { atmSeconds = 0 },
            { atmSeconds = 36 },
            { atmMatched = -1 },
            { atmUncertain = 3 },
            { atmTotal = "913" },
        }) do
            app:requestIntel()
            local sample = {
                version = 1,
                request = app.requestId,
                xp = 65,
                points = 0,
                phase = 0,
                seconds = 0,
                bundles = 2,
                portrait = 0,
                contracts = 0,
            }
            if next(change) then
                sample.atmTotal, sample.atmPaid, sample.atmMatched = 913, 304, 2
                sample.atmUncertain, sample.atmSeconds = 0, 29
            end
            for key, value in pairs(change) do
                sample[key] = value
            end
            app:receiveIntel(sample)
            app:updateIntel()
            T.equal(app.intel.xp, 65)
            T.equal(app.intel.receipt, nil)
            T.equal(app.app.rows[app.app.selected].label, "Refresh")
        end
        app:close()
        T.assert_not_called("VISE::_ADD_CASH")
    end
)
