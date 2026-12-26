--!nonstrict
-- The ghost is a HUD-only replay of this player's fastest run. Samples are
-- {elapsed ms, x m, y m}. Capping at 160 keeps each course comfortably below
-- VISE 0.9.10's 1,024 JSON nodes per key, including gates and splits.
local Pace = {}
local CAP = 160

function Pace.start(r)
    r.interval = 250
    r.trace = { { 0, math.round(r.x), math.round(r.y) } }
end

function Pace.record(r, finish)
    local ms = math.round(r.elapsed * 1000)
    local trail = r.trace
    local prev = trail[#trail]
    if ms <= prev[1] or (not finish and ms < prev[1] + r.interval) then
        return
    end
    if #trail >= CAP then
        local shorter = {}
        for i = 1, #trail, 2 do
            table.insert(shorter, trail[i])
        end
        trail = shorter
        r.trace = trail
        r.interval *= 2
    end
    table.insert(trail, { ms, math.round(r.x), math.round(r.y) })
end

local function integer(n, min, max)
    return type(n) == "number" and n >= min and n <= max and n % 1 == 0
end
local function distance(a, b, x, y)
    return math.sqrt((a - x) ^ 2 + (b - y) ^ 2)
end

-- Reject only the ghost when older data has none, or a sample is corrupt.
-- Never consult this path to decide a checkpoint, a winning time, or a reward.
function Pace.load(raw, course)
    if type(raw) ~= "table" or #raw < 2 or #raw > CAP or #course.splits < 1 then
        return nil
    end
    local samples = {}
    for i = 1, #raw do
        local row = raw[i]
        if
            type(row) ~= "table"
            or not integer(row[1], 0, 1030000)
            or not integer(row[2], -32768, 32768)
            or not integer(row[3], -32768, 32768)
        then
            return nil
        end
        local prev = samples[i - 1]
        if prev then
            local dt = row[1] - prev[1]
            if dt <= 0 or distance(prev[2], prev[3], row[2], row[3]) > dt * 0.16 + 45 then
                return nil
            end
        end
        samples[i] = { row[1], row[2], row[3] }
    end
    local first, last = samples[1], samples[#samples]
    local a, b = course.points[1], course.points[#course.points]
    if
        first[1] ~= 0
        or last[1] ~= course.splits[#course.splits]
        or distance(a.x, a.y, first[2], first[3]) > 13
        or distance(b.x, b.y, last[2], last[3]) > 19
    then
        return nil
    end
    return samples
end

function Pace.at(trace, ms)
    local lo, hi = 1, #trace
    if ms <= trace[lo][1] then
        return trace[lo][2], trace[lo][3]
    end
    if ms >= trace[hi][1] then
        return trace[hi][2], trace[hi][3]
    end
    while hi - lo > 1 do
        local mid = math.floor((lo + hi) / 2)
        if trace[mid][1] <= ms then
            lo = mid
        else
            hi = mid
        end
    end
    local a, b = trace[lo], trace[hi]
    local ratio = (ms - a[1]) / (b[1] - a[1])
    return a[2] + ratio * (b[2] - a[2]), a[3] + ratio * (b[3] - a[3])
end

-- Precompute the route bounds and reduce the background stroke to at most
-- 48 segments. The moving marker still interpolates all recorded samples.
function Pace.map(c)
    local minx, miny, maxx, maxy = math.huge, math.huge, -math.huge, -math.huge
    local function include(x, y)
        minx, miny = math.min(x, minx), math.min(y, miny)
        maxx, maxy = math.max(x, maxx), math.max(y, maxy)
    end
    for _, p in ipairs(c.points) do
        include(p.x, p.y)
    end
    local stroke = {}
    if c.ghost then
        local stride = math.ceil((#c.ghost - 1) / 48)
        for i, p in ipairs(c.ghost) do
            include(p[2], p[3])
            if (i - 1) % stride == 0 or i == #c.ghost then
                table.insert(stroke, p)
            end
        end
    end
    return {
        cx = (minx + maxx) / 2,
        cy = (miny + maxy) / 2,
        w = math.max(1, maxx - minx),
        h = math.max(1, maxy - miny),
        stroke = stroke,
    }
end

-- North is up. Amber is the selected gate, mint the personal best, white
-- the current vehicle. Only the script tick reads from the game.
function Pace.draw(c, map, index, x, y, w, h, r)
    if w < 60 or h < 54 then
        return
    end
    local ui = vise.ui
    local rect = ui.draw_rect
    local scale = math.min((w - 36) / map.w, (h - 36) / map.h)
    local function dot(px, py)
        return x + math.clamp(w / 2 + (px - map.cx) * scale, 9, w - 9),
            y + math.clamp(h / 2 - (py - map.cy) * scale, 9, h - 9)
    end
    rect(x, y, w, h, 0.028, 0.065, 0.128, 0.96, 5)
    for i = 1, 5 do
        rect(x + i * w / 6, y, 1, h, 0.17, 0.29, 0.39, 0.36, 0)
        rect(x, y + i * h / 6, w, 1, 0.17, 0.29, 0.39, 0.36, 0)
    end
    local prevX, prevY
    for _, p in ipairs(c.points) do
        local a, b = dot(p.x, p.y)
        if prevX then
            ui.draw_line(prevX, prevY, a, b, 0.4, 0.56, 0.8, 0.87, 2)
        end
        prevX, prevY = a, b
    end
    prevX, prevY = nil, nil
    for _, p in ipairs(map.stroke) do
        local a, b = dot(p[2], p[3])
        if prevX then
            ui.draw_line(prevX, prevY, a, b, 0.26, 0.95, 0.77, 0.86, 2.25)
        end
        prevX, prevY = a, b
    end
    for _, p in ipairs(c.points) do
        local a, b = dot(p.x, p.y)
        rect(a - 3, b - 3, 6, 6, 0.74, 0.79, 1, 1, 1)
    end
    local pt = c.points[index]
    local a, b = dot(pt.x, pt.y)
    ui.draw_rect_outline(a - 8, b - 8, 16, 16, 1, 0.74, 0.25, 1, 4, 2)
    rect(a - 3, b - 3, 6, 6, 1, 0.72, 0.24, 1, 2)
    if r then
        if c.ghost and index > 1 then
            local gx, gy = dot(Pace.at(c.ghost, r.elapsed * 1000))
            rect(gx - 6, gy - 6, 12, 12, 0.24, 0.96, 0.81, 1, 6)
        end
        local vx, vy = dot(r.x, r.y)
        rect(vx - 5, vy - 5, 10, 10, 0.025, 0.05, 0.12, 1, 5)
        rect(vx - 3.5, vy - 3.5, 7, 7, 1, 1, 1, 1, 4)
    end
end
return Pace
