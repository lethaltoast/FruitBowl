--!nonstrict
-- Local time trials. A course is one atomic VISE storage value. Navigation
-- uses one owned map blip and never changes a player's route or waypoint.
local Nav = require("world_nav")
local H = require("vise_helpers")
local Pace = require("fruitbowl_pace")
local Routes = {}
Routes.__index = Routes
local MAX_POINTS = 6
-- A gate recorded in person has a reliable road level. The height on a
-- map pin or a pre-existing course can be a placeholder.
local LEVEL_TOLERANCE = 5
local function finite(n)
    return type(n) == "number" and n == n and math.abs(n) < 1e9
end

local function point(x, y, z)
    if
        not finite(x)
        or not finite(y)
        or not finite(z)
        or math.abs(x) >= 32768
        or math.abs(y) >= 32768
        or (x * x + y * y) < 1
        or z < -200
        or z > 4000
    then
        return nil
    end
    return { x = math.round(x), y = math.round(y), z = math.round(z) }
end

local function dist(x, y, p)
    return Nav.dist2d(x, y, p.x, p.y)
end

local function empty()
    return { v = 1, points = {}, splits = {}, total = 0, finishes = 0 }
end

local function course(points)
    if type(points) ~= "table" or #points > MAX_POINTS then
        return nil, "Maximum six gates"
    end
    local c = empty()
    for i = 1, #points do
        local raw = points[i]
        local p = if type(raw) == "table" then point(raw.x, raw.y, raw.z) else nil
        if not p then
            return nil, "Choose a valid position"
        end
        if raw.level == true then
            p.level = true
        end
        if i > 1 then
            local length = dist(p.x, p.y, c.points[i - 1])
            if length < 150 or length > 4000 then
                return nil, "Space gates 150 m to 4 km apart"
            end
            c.total += length
            if c.total > 12000 then
                return nil, "Maximum course length is 12 km"
            end
        end
        table.insert(c.points, p)
    end
    return c
end

local function key(slot)
    return "play_course_" .. slot
end

local function loadCourse(slot)
    if not vise.storage then
        return empty()
    end
    local ok, raw = pcall(vise.storage.get, key(slot))
    if not ok or type(raw) ~= "table" or raw.v ~= 1 then
        return empty()
    end
    local c = course(raw.points)
    if not c then
        return empty()
    end
    if finite(raw.finishes) then
        c.finishes = math.clamp(math.floor(raw.finishes), 0, 999999)
    end
    if type(raw.splits) == "table" and #raw.splits == #c.points - 1 then
        local last = 0
        local limit = math.round((30 + c.total / 12) * 1000)
        for i = 1, #raw.splits do
            local split = raw.splits[i]
            local leg = dist(c.points[i].x, c.points[i].y, c.points[i + 1])
            if
                not finite(split)
                or split % 1 ~= 0
                or split <= last
                or split > limit
                or (split - last) * 0.14 < leg - 36
            then
                c.splits = {}
                break
            end
            table.insert(c.splits, split)
            last = split
        end
    end
    c.ghost = Pace.load(raw.ghost, c)
    return c
end

local function time(ms)
    return string.format(
        "%d:%02d.%02d",
        math.floor(ms / 60000),
        math.floor(ms / 1000) % 60,
        math.floor(ms / 10) % 100
    )
end

function Routes.new(play, driver)
    local self = setmetatable({
        play = play,
        driver = driver,
        slot = 1,
        slots = {},
        blips = Nav.BlipTracker.new(),
        bx = buffer.create(4),
        by = buffer.create(4),
    }, Routes)
    for i = 1, 3 do
        self.slots[i] = loadCourse(i)
    end
    return self
end

function Routes:save(c)
    self.slots[self.slot] = c
    if not vise.storage then
        return false
    end
    local ok, saved = pcall(vise.storage.set, key(self.slot), c)
    if (not ok or saved ~= true) and c.ghost then
        -- A runner with a smaller store can still keep the times and gates.
        local small = table.clone(c)
        small.ghost = nil
        ok, saved = pcall(vise.storage.set, key(self.slot), small)
        return ok and saved == true, false
    end
    return ok and saved == true, true
end

function Routes:apply(c)
    if self.play.run or not c then
        return
    end
    self.proposed = nil
    local saved = self:save(c)
    self.play:show("course")
    self.play:notify(
        if saved then "Saved   /   " .. #c.points .. " of 6 gates" else "Saved for this session only"
    )
end

function Routes:edit(mode)
    local p = self.play
    if p.run then
        return
    end
    local current = self.slots[self.slot]
    local pts = table.clone(current.points)
    if mode == "undo" then
        if #pts == 0 then
            return
        end
        table.remove(pts)
    elseif mode == "clear" then
        if #pts == 0 then
            return
        end
        pts = {}
    else
        if #pts >= MAX_POINTS then
            p:notify("Maximum six gates")
            return
        end
        local pt
        if mode == "close" and #pts >= 3 then
            pt = pts[1]
        elseif mode == "pin" then
            local ok, x, y, z = H.get_waypoint_coords()
            if ok then
                pt = point(x, y, z)
            end
        elseif mode == "here" then
            local ped = H.player_ped()
            if ped then
                local ok, x, y, z = H.entity_coords(ped, true)
                if ok then
                    pt = point(x, y, z)
                    if pt then
                        pt.level = true
                    end
                end
            end
        end
        if not pt then
            p:notify("Choose a valid location first")
            return
        end
        table.insert(pts, pt)
    end
    local candidate, err = course(pts)
    if not candidate then
        p:notify(err)
        return
    end
    if mode == "clear" or #current.splits > 0 then
        self.proposed = candidate
        p:show("course_confirm")
    else
        self:apply(candidate)
    end
end

function Routes:menu(page, action, info, choice, back)
    local p = self.play
    if page == "course_confirm" then
        p.app.subtitle = "Replace course?"
        info("Editing resets records")
        action("Keep current", back)
        action("Confirm changes", function()
            self:apply(self.proposed)
        end)
        return
    end
    self.proposed = nil
    local c = self.slots[self.slot]
    p.app.subtitle = "Street circuit"
    choice("Course", { "1", "2", "3" }, self.slot, function(slot)
        self.slot = slot
        p:show("course")
    end)
    info(string.format("%d/6 gates   %d m", #c.points, math.floor(c.total)))
    if #c.splits > 0 then
        info("Best   " .. time(c.splits[#c.splits]))
    end
    if #c.points >= 2 then
        action("Race", function()
            self:begin()
        end, tostring(c.finishes) .. (if c.finishes == 1 then " run" else " runs"))
        action("Track map", function()
            self.cursor = 1
            self.preview = Pace.map(c)
            p:show("track")
        end)
        choice("Race map", { "Off", "On" }, if p.paceMap then 2 else 1, function(mode)
            p:setPaceMap(mode == 2)
        end)
    else
        info("Add at least two gates")
    end
    if #c.points < MAX_POINTS then
        action("Add map pin", function()
            self:edit("pin")
        end)
        action("Add my position", function()
            self:edit("here")
        end)
        if #c.points >= 3 and dist(c.points[1].x, c.points[1].y, c.points[#c.points]) >= 150 then
            action("Close loop", function()
                self:edit("close")
            end)
        end
    end
    if #c.points > 0 then
        action("Undo last gate", function()
            self:edit("undo")
        end)
        action("Clear course", function()
            self:edit("clear")
        end)
    end
    action("Back", back)
end

function Routes:mapInput()
    local function pressed(pad, key)
        return vise.input.pad_just_pressed(pad) or vise.input.just_pressed(key)
    end
    local n = #self.slots[self.slot].points
    if pressed("B", "BACKSPACE") or n < 2 then
        self.play:back()
    elseif pressed("DPAD_LEFT", "LEFT") then
        self.cursor = (self.cursor - 2) % n + 1
    elseif pressed("DPAD_RIGHT", "RIGHT") then
        self.cursor = self.cursor % n + 1
    elseif pressed("A", "ENTER") then
        self:begin()
    end
end

function Routes:drawMap(x, y, w, h)
    local c = self.slots[self.slot]
    if not self.preview or #c.points < 2 or w < 143 or h < 152 then
        return
    end
    local i = self.cursor
    local text = vise.ui.draw_text
    text(
        x + 6,
        y + 4,
        string.format("Gate %d/%d    %d m", i, #c.points, math.round(c.total)),
        0.93,
        0.97,
        1,
        1
    )
    local split = c.splits[i - 1]
    text(
        x + 6,
        y + 25,
        if i == 1 then "Start" elseif split then "PB   " .. time(split) else "No split yet",
        1,
        0.74,
        0.25,
        1
    )
    Pace.draw(c, self.preview, i, x + 4, y + 49, w - 8, h - 99)
    text(
        x + 6,
        y + h - 44,
        if c.ghost then "Personal best path" else "North up   /   Gates",
        0.42,
        0.96,
        0.75,
        1
    )
    text(x + 6, y + h - 22, "L/R Gate   A/Enter Race", 0.93, 0.97, 1, 1)
end

function Routes:unmark()
    if self.mark and self.blips:count() > 0 then
        self.blips:remove_blip(self.mark)
    end
    self.mark = nil
end

function Routes:gate(r, i)
    self:unmark()
    local pt = r.course.points[i]
    r.index = i
    r.left = dist(r.x, r.y, pt)
    r.levelGap, r.bearing, r.nextHeading = nil, "", r.elapsed
    r.screen = false
    self.mark = self.blips:add_coord_blip(pt.x, pt.y, pt.z, { color = Nav.COLORS.YELLOW, scale = 0.9 })
end

function Routes:begin()
    local p, c = self.play, self.slots[self.slot]
    if p.run or #c.points < 2 then
        return
    end
    local ped, veh = self.driver()
    if not ped then
        p:notify("Take the driver seat first")
        return
    end
    local ok, x, y, z = H.entity_coords(veh, true)
    if not ok or not point(x, y, z) then
        p:notify("GPS offline")
        return
    end
    local r = {
        route = true,
        course = c,
        map = Pace.map(c),
        ped = ped,
        veh = veh,
        x = x,
        y = y,
        z = z,
        elapsed = 0,
        limit = 300,
        grace = 0,
        ready = 0,
        splits = {},
        bearing = "",
        nextHeading = 0,
        slot = self.slot,
    }
    self:gate(r, 1)
    p.run = r
    p:close()
    p:notify("Stop at the first gate for 3 seconds")
end

function Routes:complete(r)
    local p, c = self.play, r.course
    if p.run ~= r or r.done then
        return
    end
    r.done = true
    local elapsed = r.splits[#r.splits]
    local best = c.splits[#c.splits]
    local record = not best or elapsed < best
    if record then
        c.splits = table.clone(r.splits)
        c.ghost = Pace.load(r.trace, c)
    end
    c.finishes = math.min(999999, c.finishes + 1)
    local saved, replay = self:save(c)
    local gold = r.elapsed <= 15 + c.total / 18
    local silver = r.elapsed <= 20 + c.total / 14
    local rate = if gold then 1.25 elseif silver then 1.1 else 1
    local medal = if gold then "Gold" elseif silver then "Silver" else "Bronze"
    local award = math.floor((75 * (#c.points - 1) + c.total * 0.25) * rate)
    local paid = p.api.pay(award)
    local money = if paid > 0 then "+$" .. paid else "No credit"
    local note = if not saved
        then "   /   Unsaved"
        elseif replay == false then "   /   No replay"
        elseif record then "   /   PB"
        else ""
    p:finish(medal .. "   " .. time(elapsed) .. "   /   " .. money .. note)
end

function Routes:guide(r, pt)
    if r.levelGap then
        r.bearing = if r.levelGap > 0 then "Above" else "Below"
        r.nextHeading = r.elapsed
    elseif r.elapsed >= r.nextHeading then
        r.nextHeading = r.elapsed + 0.15
        local ok, heading = H.entity_heading(r.veh)
        if ok and finite(heading) then
            local delta = Nav.angle_delta(heading, Nav.heading_between(r.x, r.y, pt.x, pt.y))
            r.bearing = if math.abs(delta) > 2.55
                then "Behind"
                elseif math.abs(delta) < 0.4 then "Ahead"
                elseif delta > 0 then "Left"
                else "Right"
        else
            r.bearing = ""
        end
    end
    r.screen = false
    if r.left > 250 then
        return
    end
    local ok, visible = pcall(
        vise.native.call,
        "GRAPHICS::GET_SCREEN_COORD_FROM_WORLD_COORD",
        "v3,buf,buf->b",
        pt.x,
        pt.y,
        pt.z + 1.5,
        self.bx,
        self.by
    )
    if ok and visible then
        local x, y = buffer.readf32(self.bx, 0), buffer.readf32(self.by, 0)
        if x > 0 and x < 1 and y > 0 and y < 1 then
            r.screen, r.sx, r.sy = true, x, y
        end
    end
end

function Routes:tick(r, dt)
    local c, p = r.course, self.play
    local pt = c.points[r.index]
    r.left = dist(r.x, r.y, pt)
    local radius = if r.index == 1 then 12 else 18
    local dz = if pt.level then pt.z - r.z else 0
    r.levelGap = if r.left <= radius and math.abs(dz) > LEVEL_TOLERANCE then dz else nil
    local reached = r.left <= radius and not r.levelGap
    self:guide(r, pt)
    if r.index == 1 then
        if reached then
            local ok, speed = pcall(vise.native.call, "ENTITY::GET_ENTITY_SPEED", "h->f32", r.veh)
            if ok and finite(speed) and math.abs(speed) < 1.5 then
                r.ready += dt
            else
                r.ready = 0
            end
        else
            r.ready = 0
        end
        if r.ready >= 3 then
            r.elapsed, r.nextHeading = 0, 0
            r.limit = 30 + c.total / 12
            Pace.start(r)
            self:gate(r, 2)
            p:notify("GO   /   Pass each gate in order")
        end
        return
    end
    Pace.record(r, reached and r.index == #c.points)
    if not reached then
        return
    end
    local split = math.round(r.elapsed * 1000)
    local last = r.splits[#r.splits] or 0
    local length = dist(pt.x, pt.y, c.points[r.index - 1])
    -- Reject checkpoint warps even if individual steps pass the jump guard.
    if (split - last) * 0.14 < length - 36 then
        p:finish("Course interrupted")
        return
    end
    table.insert(r.splits, split)
    if r.index >= #c.points then
        self:complete(r)
        return
    end
    local previous = c.splits[#r.splits]
    p:notify(
        if previous
            then string.format("Split   %s   /   %+.2fs", time(split), (split - previous) / 1000)
            else "Split   " .. time(split)
    )
    self:gate(r, r.index + 1)
end

function Routes:draw(r, w, h, banner)
    local info = if r.index == 1
        then (if r.left <= 12 and not r.levelGap
            then "Stop   /   " .. math.max(0, math.ceil(3 - r.ready)) .. "s"
            else "Reach start")
        else string.format("Gate %d/%d   %.1fs", r.index, #r.course.points, r.elapsed)
    banner(
        40,
        string.format(
            "%s   /   %s %dm   /   %ds left",
            info,
            r.bearing,
            math.ceil(if r.levelGap then math.abs(r.levelGap) else r.left),
            math.ceil(r.limit - r.elapsed)
        )
    )
    if self.play.paceMap and r.map and h > 400 and w > 720 then
        Pace.draw(r.course, r.map, r.index, 20, 116, 178, 126, r)
        vise.ui.draw_rect(20, 242, 178, 23, 0.04, 0.075, 0.14, 0.93, 2)
        vise.ui.draw_text(32, 245, "You", 1, 1, 1, 1)
        vise.ui.draw_text(85, 245, "Gate", 1, 0.74, 0.25, 1)
        if r.course.ghost then
            vise.ui.draw_text(150, 245, "PB", 0.26, 0.95, 0.77, 1)
        end
    end
    if r.screen and (r.left > 12 or r.levelGap) then
        local ui = vise.ui
        local x, y = math.clamp(w * r.sx, 24, w - 24), math.clamp(h * r.sy, 28, h - 28)
        ui.draw_rect(x - 20, y - 12, 40, 24, 0.05, 0.08, 0.12, 0.94, 5)
        ui.draw_text(x - 11, y - 8, "#" .. r.index, 1, 0.79, 0.3, 1)
        ui.draw_line(x - 11, y + 15, x, y + 21, 1, 0.79, 0.3, 1, 3)
        ui.draw_line(x, y + 21, x + 11, y + 15, 1, 0.79, 0.3, 1, 3)
    end
end

function Routes:cleanup()
    self:unmark()
    self.blips:cleanup()
    self.blips:tick()
end

return Routes
