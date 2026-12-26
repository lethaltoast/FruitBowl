--!nonstrict
-- Night Run. Three lanes, three lives and one rechargeable shield.
-- Distance drives every gate so faster waves can never overtake slower ones.
local Game = {}
Game.__index = Game
local CROSS = 0.81
local SPACING = 0.57
local function pressed(btn, key)
    return vise.input.just_pressed(key) or vise.input.pad_just_pressed(btn)
end
local function clampLane(n)
    return math.clamp(n, 1, 3)
end

function Game.new(best, seed)
    return setmetatable({
        phase = "ready",
        best = best,
        score = 0,
        lives = 3,
        streak = 0,
        waves = {},
        sequence = 0,
        seed = math.max(1, math.floor(seed) % 2147483647),
        lane = 2,
        position = 2,
        travel = 0,
        next = 0,
        shield = 0,
        charge = true,
        flash = 0,
    }, Game)
end

function Game:randomLane()
    self.seed = (self.seed * 16807) % 2147483647
    return 1 + self.seed % 3
end

function Game:spawn()
    self.sequence += 1
    local safe = self:randomLane()
    local first = 1 + (safe - 1 + (if self:randomLane() == 1 then 1 else 2)) % 3
    local blocked = { false, false, false }
    blocked[first] = true
    if self.sequence > 4 and self.sequence % 3 ~= 1 then
        for i = 1, 3 do
            blocked[i] = i ~= safe
        end
    end
    table.insert(
        self.waves,
        { at = self.next, blocked = blocked, gem = if self.sequence % 3 == 0 then safe else nil }
    )
    self.next += SPACING
end

function Game:cross(wave)
    local lane = clampLane(math.round(self.position))
    local hit = wave.blocked[lane]
    if hit and self.shield <= 0 then
        self.lives -= 1
        self.flash = 0.33
        self.streak = 0
        if self.lives <= 0 then
            self.phase = "over"
        end
        return
    end
    self.streak += 1
    self.score += if self.streak % 5 == 0 then 3 else 1
    if wave.gem == lane then
        self.score += 5
        self.charge = true
    end
    self.best = math.max(self.score, self.best)
end

-- Called with a bounded gameplay delta. A crossing is resolved once even if
-- a frame ends beyond the player's row. Collision and drawing share position.
function Game:step(dt, steer, accept)
    if self.phase == "ready" then
        if accept then
            self.phase = "driving"
        end
        return
    end
    if self.phase == "over" then
        return
    end
    dt = math.clamp(dt, 0, 0.1)
    self.lane = clampLane(self.lane + steer)
    self.position += math.clamp(self.lane - self.position, -dt * 8, dt * 8)
    self.flash = math.max(0, self.flash - dt)
    self.shield = math.max(0, self.shield - dt)
    if accept and self.charge and self.shield <= 0 then
        self.charge = false
        self.shield = 2
    end
    self.travel += dt * (0.43 + math.min(0.43, self.sequence * 0.009))
    if self.travel >= self.next then
        self:spawn()
    end
    for i = #self.waves, 1, -1 do
        local wave = self.waves[i]
        if self.travel - wave.at >= CROSS then
            table.remove(self.waves, i)
            self:cross(wave)
        end
    end
end

function Game:input(dt)
    if pressed("B", "BACKSPACE") then
        return "exit"
    end
    local accept = pressed("A", "ENTER")
    if self.phase == "over" and accept then
        return "retry"
    end
    local dir = (if pressed("DPAD_RIGHT", "RIGHT") then 1 else 0)
        - (if pressed("DPAD_LEFT", "LEFT") then 1 else 0)
    self:step(dt, dir, accept)
    return nil
end

local function text(x, y, s, bright)
    vise.ui.draw_text(x, y, s, if bright then 0.44 else 0.96, 0.96, 1, 1)
end

local function car(x, y, size, mine, shield)
    local rect = vise.ui.draw_rect
    local l, t = x - size * 0.315, y - size * 0.5
    local w = size * 0.63
    if shield then
        vise.ui.draw_rect_outline(l - 3, t - 3, w + 6, size + 6, 0.16, 1, 0.98, 1, 5, 2)
    end
    rect(l - 1, t + 2, w + 2, size, 0.03, 0.04, 0.11, 0.75, 3)
    if mine then
        rect(l, t, w, size, 0.13, 0.92, 0.88, 1, 3)
    else
        rect(l, t, w, size, 1, 0.29, 0.39, 1, 3)
    end
    rect(l + w * 0.13, t + 0.2 * size, w * 0.74, 0.43 * size, 0.08, 0.1, 0.23, 1, 2)
    rect(l + w * 0.2, t + 0.32 * size, w * 0.60, 0.18 * size, 0.25, 0.37, 0.58, 1, 0)
    for _, dx in ipairs({ 0.1, 0.65 }) do
        rect(l + w * dx, t + 1, w * 0.25, math.max(1, 0.08 * size), 1, 0.96, 0.67, 1, 1)
        rect(l + w * dx, t + size * 0.82, w * 0.25, math.max(1, 0.08 * size), 1, 0.31, 0.11, 1, 1)
    end
end

function Game:draw(x, y, w, h)
    local ui = vise.ui
    local rect = ui.draw_rect
    if w < 145 or h < 160 then
        text(x + 2, y + 5, "Enlarge phone", true)
        return
    end
    local mid = x + w * 0.5
    local top = y + 34
    local sky = math.min(90, h * 0.19)
    local horizon = top + sky
    local road = h - 59 - sky
    local scale = math.min(w * 0.18, road * 0.19, 54)
    local function band(z)
        return w * (0.31 + z * 0.61)
    end
    local function screen(lane, z)
        return mid + (lane - 2) * band(z) / 3, horizon + z * road
    end
    -- A small dusk skyline built from the standard HUD primitives.
    rect(x, top, w, sky + road, 0.08, 0.06, 0.22, 1, 0)
    for i = 0, 7 do
        rect(x, top + i * sky / 8, w, sky / 8 + 1, 0.28 + 0.065 * i, 0.12 + 0.021 * i, 0.45 + 0.016 * i, 1, 0)
    end
    rect(mid - sky * 0.25, top + sky * 0.16, sky * 0.5, sky * 0.5, 1, 0.77, 0.43, 1, sky * 0.25)
    for i = 0, 15 do
        local block = w / 16
        local bh = sky * (0.18 + 0.075 * ((i * 7 + 3) % 6))
        rect(x + i * block, horizon - bh, block, bh, 0.065, 0.08, 0.21, 1, 0)
        if bh > 10 then
            rect(x + i * block + 2, horizon - bh + 3, block * 0.36, 2, 1, 0.56, 0.26, 1, 0)
        end
    end
    for i = 0, 19 do
        local width = band(i / 20)
        rect(mid - width / 2, horizon + road * i / 20, width, road / 20 + 0.5, 0.12, 0.14, 0.26, 1, 0)
    end
    for _, side in ipairs({ -1, 1 }) do
        ui.draw_line(
            mid + side * band(0) * 0.5,
            horizon,
            mid + side * band(1) * 0.5,
            horizon + road,
            1,
            0.3,
            0.61,
            1,
            2
        )
        for i = 0, 6 do
            local z = (i / 7 + self.travel) % 1
            local z2 = math.min(1, z + 0.035 + z * 0.04)
            ui.draw_line(
                mid + side * band(z) / 6,
                horizon + z * road,
                mid + side * band(z2) / 6,
                horizon + z2 * road,
                0.76,
                0.81,
                0.98,
                0.85,
                1.5
            )
        end
    end
    for i = #self.waves, 1, -1 do
        local wave = self.waves[i]
        local z = self.travel - wave.at
        for lane = 1, 3 do
            local cx, cy = screen(lane, z)
            local size = scale * (0.45 + 0.6 * z)
            if wave.blocked[lane] then
                car(cx, cy, size, false, false)
            elseif wave.gem == lane then
                local s = size * 0.5
                rect(cx - s / 2, cy - s / 2, s, s, 0.11, 0.94, 0.91, 1, 3)
                rect(cx - s * 0.25, cy - s * 0.25, s / 2, s / 2, 0.02, 0.11, 0.27, 1, 1)
            end
        end
    end
    local px, py = screen(self.position, CROSS)
    if self.flash <= 0 or math.floor(self.flash * 20) % 2 == 0 then
        car(px, py, scale, true, self.shield > 0)
    end
    text(x + 3, y, "Score " .. self.score .. "   Best " .. self.best, false)
    text(
        x + 3,
        y + 16,
        "Lives "
            .. self.lives
            .. "   "
            .. (
                if self.shield > 0
                    then "Shield on"
                    elseif self.charge then "A / Enter shield"
                    else "Find a cell"
            ),
        true
    )
    if self.phase ~= "driving" then
        local yy = horizon + road * 0.19
        rect(x + 4, yy, w - 8, 45, 0.025, 0.04, 0.13, 0.95, 5)
        text(x + 11, yy + 5, if self.phase == "ready" then "NIGHT RUN" else "FINISH   " .. self.score, true)
        text(
            x + 11,
            yy + 23,
            if self.phase == "ready" then "A / Enter   Drive" else "A / Enter   Retry",
            false
        )
    end
    text(
        x + 3,
        y + h - 19,
        if self.phase == "ready" then "Dodge red, take cyan" else "Left / Right   Steer",
        false
    )
end

return Game
