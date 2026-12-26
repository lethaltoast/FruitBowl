local T = require("vise_test")
local Play = require("fruitbowl_play")
local function mockPlay()
    return Play.new({
        balances = function()
            return { wallet = 1000000, bank = 999999999, stash = 345883 }
        end,
        repair = function() end,
        filter = function() end,
        command = function() end,
    })
end

T.test("PhoneApp handles keyboard and controller navigation, wraparound and cancellation", function()
    T.reset()
    local app = mockPlay()
    app:open()
    T.truthy(app.app.visible)
    local function drive(key, pad)
        if pad then
            T.pad_hold(key)
        else
            T.hold(key)
        end
        T.wait(0)
        local action = app.app:handle_input()
        if pad then
            T.pad_release(key)
        else
            T.release(key)
        end
        T.wait(20)
        T.truthy(action, key)
        return action
    end
    drive("UP")
    T.equal(app.app.selected, 7)
    drive("DPAD_UP", true)
    T.equal(app.app.selected, 6)
    drive("A", true)
    T.equal(app.page, "tools")
    drive("DOWN")
    drive("DOWN")
    drive("DOWN")
    drive("ENTER")
    T.equal(app.page, "city")
    drive("DPAD_RIGHT", true)
    T.equal(app.app.rows[1].value, 2)
    drive("BACKSPACE")
    T.equal(app.page, "tools")
    drive("B", true)
    T.equal(app.page, "main")
    drive("B", true)
    T.equal(app.app.visible, false)
end)

T.test("Play respects other overlays and successfully releases its own focus on unload", function()
    T.reset()
    local app = mockPlay()
    local phone = vise.gameui.phone
    T.truthy(phone.overlay_set(11223, true, "Other app"))
    app:open()
    T.equal(app.app.visible, false)
    T.equal(phone.screen_state().overlay_token, 11223)
    T.truthy(phone.overlay_set(11223, false))
    app:open()
    T.truthy(app.app.visible)
    T.equal(phone.screen_state().overlay_label, "FruitBowl Play")
    app:unload()
    T.equal(phone.screen_state().native_overlay_busy, false)
end)
