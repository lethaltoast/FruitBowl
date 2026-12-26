--!strict
-- ZeroDay Contracts v3.2.0 — vcOS Ops vs Fokk Surveillance & Leonida State (VISE 1.0.1)
-- - 3 genuinely distinct contracts:
--     1. cred_heist     : Credential Breach (human ped -> manual [X] Hack Credentials with Blue/Red AOE ring -> Leave the area)
--     2. tail_track     : Vehicle Sabotage (target vehicle -> vcOS Eject All / Spin Out / RC Drive -> Leave the area)
--     3. fixer_takedown : vcOS Enforcer Takedown (human ped -> eliminate/KO, Shock Phone won't suffice -> Leave the area)
-- - Marks target with ENTITY::SET_ENTITY_AS_MISSION_ENTITY + entity-attached "Contract Target" blip so it NEVER disappears.
-- - Keeps target's real name + Fokk/vcOS occupation & update consistent through the entire contract (including "Leave the area").
-- - Clean concise Recent Activity log: Left = "+$3,100" or "Failed", Right = contract name.
-- - Native GTA VI toast only ("ZeroDay Contract Completed: Earned $X,XXX" / "ZeroDay Contract Failed: ...") + custom MP3s.

local ViseHelpers = require("vise_helpers")
local GameUI = require("game_ui")
local WorldNav = require("world_nav")

local ZeroDay = {}

-- Runtime-verified GTA VI 1.0.2.1 styles & colours
local BLIP_STYLE_OBJECTIVE = 0x1857A152
local BLIP_STYLE_CAR       = 0xAC6A6B7B
local COLOR_MISSION_BLUE   = 0x0490DEB3 -- ZeroDay Blue
local GPS_SLOT             = 1
local FLEECA_WALLET_BUCKET = 0x96F2DE61

type TargetProfile = {
    name: string,
    job: string,
    update: string,
    age: number,
}

local MALE_FIRST_NAMES = {
    "Marcus", "Devon", "Caleb", "Rico", "Derrick", "Trevor", "Malik", "Victor",
    "Carlos", "Hector", "Brandon", "Julian", "Omar", "Gabe", "Travis", "Dante",
}
local FEMALE_FIRST_NAMES = {
    "Tasha", "Priya", "Hannah", "Nadia", "Elena", "Sofia", "Chloe", "Kendra",
    "Maya", "Valeria", "Camila", "Bianca", "Simone", "Brianna", "Jade", "Sienna",
}
local LAST_NAMES = {
    "Delgado", "Holloway", "Kowalski", "Morales", "Vance", "Alvarez", "Brooks",
    "Okafor", "Serrano", "Whitman", "Castillo", "Mercer", "Navarro", "Pruitt",
}

local ROLE_TEMPLATES: { [string]: { { job: string, update: string, age_min: number, age_max: number } } } = {
    cred_heist = {
        { job = "Fokk ALPR Field Tech",      update = "Uploaded 400 residents' plates to Vice PD",     age_min = 24, age_max = 40 },
        { job = "Fokk Cloud Data Broker",    update = "Selling Ring doorbell feeds to bounty hunters", age_min = 28, age_max = 48 },
        { job = "vcOS Municipal Contractor", update = "Left root password on a sticky note at Ron's",  age_min = 23, age_max = 39 },
        { job = "Fokk Camera Auditor",       update = "Bragged about tracking ex via street cams",     age_min = 30, age_max = 52 },
    },
    tail_track = {
        { job = "Fokk Mobile ALPR Unit",     update = "Scanning every license plate within 3 blocks",  age_min = 26, age_max = 46 },
        { job = "Leonida Stingray Driver",   update = "Intercepting burner phone calls in traffic",    age_min = 29, age_max = 49 },
        { job = "Fokk Telemetry Fleet",      update = "Hauling unencrypted Downtown cam servers",      age_min = 25, age_max = 44 },
    },
    fixer_takedown = {
        { job = "vcOS Field Enforcer",       update = "Tased a teen for spray-painting an ALPR pole",  age_min = 28, age_max = 45 },
        { job = "Fokk Tactical Contractor",  update = "Runs stingray cell towers out of unmarked SUVs", age_min = 31, age_max = 50 },
        { job = "Leonida Compliance Officer", update = "Confiscated 19 burner phones this week",       age_min = 27, age_max = 44 },
        { job = "Fokk Armed Asset Recovery", update = "Cleared for lethal force on camera vandals",    age_min = 30, age_max = 49 },
    },
}

local VEHICLE_PROFILES: { TargetProfile } = {
    { name = "Fokk Vehicle",          job = "Fokk Mobile ALPR Unit",     update = "Scanning every plate within 3 blocks", age = 0 },
    { name = "vcOS Vehicle",          job = "Leonida Surveillance Fleet", update = "Intercepting cell traffic on patrol",  age = 0 },
    { name = "Fokk Telemetry Unit",   job = "Fokk Mesh Ops",              update = "Hauling Downtown camera relay gear",   age = 0 },
    { name = "Government Vehicle",    job = "State Compliance Division",  update = "Automated license-plate enforcement",  age = 0 },
}

local function make_profile(kind: string, is_male: boolean): TargetProfile
    if kind == "tail_track" then
        return VEHICLE_PROFILES[math.random(1, #VEHICLE_PROFILES)]
    end
    local fn_list = if is_male then MALE_FIRST_NAMES else FEMALE_FIRST_NAMES
    local fn = fn_list[math.random(1, #fn_list)]
    local ln = LAST_NAMES[math.random(1, #LAST_NAMES)]
    local list = ROLE_TEMPLATES[kind] or ROLE_TEMPLATES.cred_heist
    local r = list[math.random(1, #list)]
    return {
        name = fn .. " " .. ln,
        job = r.job,
        update = r.update,
        age = math.random(r.age_min, r.age_max),
    }
end

type ContractState = {
    kind: string,
    title: string,
    profile: TargetProfile,
    phase: "approach" | "escape",
    reward: number,
    entity: string,
    is_veh: boolean,
    blip_id: number?,
    origin_x: number,
    origin_y: number,
    origin_z: number,
    last_gps_x: number,
    last_gps_y: number,
    hack_started: boolean,
    veh_sabotaged: boolean,
    progress: number,
    duration: number,
    clock: number,
    hud_accum: number,
    oor_elapsed: number,
    last_tether: string,
}

local ACTIVE: ContractState? = nil
local COMPLETED_COUNT = 0
local tracker = WorldNav.BlipTracker.new()
local arr_ptr_buf = buffer.create(8)

local function log(msg: string)
    if type(vise.log) == "function" then
        pcall(vise.log, "[ZeroDay] " .. msg)
    end
end

local function joaat(s: string): number
    if type(vise.joaat) == "function" then
        local ok, h = pcall(vise.joaat, s)
        if ok and type(h) == "number" then return h end
    end
    return 0
end

local function rand_payout(min_amt: number, max_amt: number): number
    local steps = math.max(1, math.floor((max_amt - min_amt) / 50))
    return min_amt + math.random(0, steps) * 50
end

local function format_money(n: number): string
    local s = tostring(math.floor(n))
    local out = s:reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", "")
    return "$" .. out
end

local function emit_sfx(file_name: string)
    if type(vise.events) == "table" and type(vise.events.emit) == "function" then
        pcall(vise.events.emit, "vcos:sfx", file_name)
    end
end

-- Left side = amount or "Failed", Right side = contract type (clean, zero overlap!)
local function emit_activity(left: string, right: string)
    if type(vise.events) == "table" and type(vise.events.emit) == "function" then
        pcall(vise.events.emit, "vcos:activity", left .. "|" .. right)
    end
end

local function emit_tether(color_state: string)
    if type(vise.events) == "table" and type(vise.events.emit) == "function" then
        pcall(vise.events.emit, "dedsec:tether", color_state)
    end
end

local function emit_hud(active: boolean, obj: string, hint: string, pct: number, warn: boolean, notice_kind: string?, notice_text: string?)
    if type(vise.events) ~= "table" or type(vise.events.emit) ~= "function" then return end
    local payload = string.format("%s~%s~%s~%d~%s~%s~%s~",
        if active then "1" else "0",
        (obj:gsub("~", " ")),
        (hint:gsub("~", " ")),
        math.clamp(math.floor(pct), 0, 100),
        if warn then "1" else "0",
        notice_kind or "",
        ((notice_text or ""):gsub("~", " "))
    )
    pcall(vise.events.emit, "dedsec:hud", payload)
end

local function emit_target_sync(handle: string?, prof: TargetProfile?, kind: string, hack_started: boolean)
    if type(vise.events) ~= "table" or type(vise.events.emit) ~= "function" then return end
    if handle == nil or handle == "" or prof == nil then
        pcall(vise.events.emit, "dedsec:target", "~~~~~~")
        return
    end
    local payload = string.format("%s~%s~%s~%s~%s~%d~%s",
        handle,
        (prof.name:gsub("~", " ")),
        kind,
        (prof.job:gsub("~", " ")),
        (prof.update:gsub("~", " ")),
        prof.age,
        if hack_started then "1" else "0"
    )
    pcall(vise.events.emit, "dedsec:target", payload)
end

local function show_native_notice(kind: string, title: string, body: string)
    -- Native GTA toast + top-right +$MONEY notification slot in vcos-overlay!
    pcall(function() GameUI.hud.show("toast", title, body) end)
    local full = if #body > 0 then (title .. ": " .. body) else title
    emit_hud(ACTIVE ~= nil, "", "", 0, kind == "fail", kind, full)
end

-- Listen to manual [X] Credential Breach start AND Vehicle Sabotage triggers from vcos.luau!
if type(vise.events) == "table" and type(vise.events.on) == "function" then
    pcall(vise.events.on, "dedsec:hack_start", function(payload: any)
        local c = ACTIVE
        if c ~= nil and c.phase == "approach" and c.kind == "cred_heist" then
            if type(payload) == "string" and payload == c.entity and not c.hack_started then
                c.hack_started = true
                c.oor_elapsed = 0.0
                emit_target_sync(c.entity, c.profile, c.kind, true)
                log("Manual [X] Credential Breach initiated on " .. c.profile.name)
            end
        end
    end)
    pcall(vise.events.on, "dedsec:veh_sabotaged", function(payload: any)
        local c = ACTIVE
        if c ~= nil and c.phase == "approach" and c.kind == "tail_track" then
            if type(payload) == "string" and payload == c.entity then
                c.veh_sabotaged = true
                log("Vehicle Sabotage triggered via vcOS on target vehicle!")
            end
        end
    end)
end

local function has_native(name: string): boolean
    if not vise.native.available() then return false end
    if type(vise.native.resolve) == "function" then
        local ok, addr = pcall(vise.native.resolve, name)
        return ok and addr ~= nil
    end
    return true
end

local function entity_exists(h: string?): boolean
    if type(h) ~= "string" or not vise.native.handle_valid(h) then return false end
    local ok, ex = pcall(vise.native.call, "ENTITY::DOES_ENTITY_EXIST", "h->b", h)
    return ok and ex == true
end

local function ped_is_dead_or_down(h: string): boolean
    if has_native("PED::IS_PED_DEAD_OR_DYING") then
        local ok, d = pcall(vise.native.call, "PED::IS_PED_DEAD_OR_DYING", "h,b->b", h, true)
        if ok and d == true then return true end
    end
    if has_native("ENTITY::IS_ENTITY_DEAD") then
        local ok, d = pcall(vise.native.call, "ENTITY::IS_ENTITY_DEAD", "h,b->b", h, false)
        if ok and d == true then return true end
    end
    if has_native("ENTITY::GET_ENTITY_HEALTH") then
        local ok, hp = pcall(vise.native.call, "ENTITY::GET_ENTITY_HEALTH", "h->i32", h)
        if ok and type(hp) == "number" and hp <= 0 then return true end
    end
    return false
end

local function entity_coords(h: string): (boolean, number, number, number)
    local ok, x, y, z = pcall(vise.native.call, "ENTITY::GET_ENTITY_COORDS", "h,b->v3", h, true)
    if ok and type(x) == "number" and type(y) == "number" and type(z) == "number" then
        return true, x, y, z
    end
    return false, 0, 0, 0
end

local function is_human_ped(h: string): boolean
    if not has_native("PED::IS_PED_HUMAN") then return true end
    local ok, is_h = pcall(vise.native.call, "PED::IS_PED_HUMAN", "h->b", h)
    return not ok or is_h == true
end

local function read_nearby_array(native_name: string, me: string): { string }
    if not has_native(native_name) or type(vise.memory) ~= "table" or type(vise.memory.read) ~= "function" then
        return {}
    end
    buffer.writeu32(arr_ptr_buf, 0, 0)
    buffer.writeu32(arr_ptr_buf, 4, 0)
    local ok_c: boolean
    if native_name == "PED::GET_PED_NEARBY_PEDS" then
        ok_c = pcall(vise.native.call, native_name, "h,buf,i32->", me, arr_ptr_buf, -1)
    else
        ok_c = pcall(vise.native.call, native_name, "h,buf->", me, arr_ptr_buf)
    end
    if not ok_c then return {} end
    local lo, hi = buffer.readu32(arr_ptr_buf, 0), buffer.readu32(arr_ptr_buf, 4)
    if lo == 0 and hi == 0 then return {} end
    local addr_hex = string.format("0x%08X%08X", hi, lo)
    local ok_h, hdr = pcall(vise.memory.read, addr_hex, 0x28)
    if not ok_h or hdr == nil then return {} end
    local count, cap, elem_size = buffer.readu32(hdr, 0x08), buffer.readu32(hdr, 0x0C), buffer.readu32(hdr, 0x10)
    if elem_size ~= 16 or count == 0 or count > 4096 or (cap > 0 and count > cap) then return {} end
    local n = math.min(count, 64)
    local ok_f, full = pcall(vise.memory.read, addr_hex, 0x28 + n * 16)
    if not ok_f or full == nil then return {} end
    local out: { string } = {}
    for i = 0, n - 1 do
        local h = buffer.readstring(full, 0x28 + i * 16, 16)
        if h ~= me and vise.native.handle_valid(h) then
            table.insert(out, h)
        end
    end
    return out
end

local function pick_furthest_ped(me: string, px: number, py: number, pz: number): (string?, number, number, number, number)
    local list = read_nearby_array("PED::GET_PED_NEARBY_PEDS", me)
    local best: string? = nil
    local best_d = -1.0
    local bx, by, bz = px, py, pz
    for _, h in ipairs(list) do
        if entity_exists(h) and not ped_is_dead_or_down(h) and is_human_ped(h) then
            local ok, x, y, z = entity_coords(h)
            if ok then
                local d = WorldNav.dist3d(px, py, pz, x, y, z)
                if d >= 25.0 and d <= 220.0 and d > best_d then
                    best, best_d, bx, by, bz = h, d, x, y, z
                end
            end
        end
    end
    return best, best_d, bx, by, bz
end

local function pick_furthest_veh(me: string, px: number, py: number, pz: number): (string?, number, number, number, number)
    local list = read_nearby_array("PED::GET_PED_NEARBY_VEHICLES", me)
    local my_veh = ViseHelpers.current_vehicle(me)
    local best: string? = nil
    local best_d = -1.0
    local bx, by, bz = px, py, pz
    for _, v in ipairs(list) do
        if v ~= my_veh and entity_exists(v) then
            local ok, x, y, z = entity_coords(v)
            if ok then
                local d = WorldNav.dist3d(px, py, pz, x, y, z)
                if d >= 10.0 and d <= 240.0 and d > best_d then
                    best, best_d, bx, by, bz = v, d, x, y, z
                end
            end
        end
    end
    return best, best_d, bx, by, bz
end

local active_gameui_blip: number? = nil

local function clear_nav()
    if active_gameui_blip ~= nil then
        pcall(GameUI.remove_blip, active_gameui_blip)
        active_gameui_blip = nil
    end
    tracker:cleanup()
end

local function attach_target_marker(entity: string, x: number, y: number, z: number, is_veh: boolean): number?
    clear_nav()
    -- Lock entity as mission entity so it NEVER despawns or drops tracking!
    if has_native("ENTITY::SET_ENTITY_AS_MISSION_ENTITY") then
        pcall(vise.native.call, "ENTITY::SET_ENTITY_AS_MISSION_ENTITY", "h,b,b->", entity, true, true)
    end
    -- Always use the pink objective dot style for ALL contract targets (including vehicles!)
    local style = BLIP_STYLE_OBJECTIVE
    -- Use GameUI.blip with `text = "Contract Target"` so holding D-Pad Down / map details shows "Contract Target"!
    local ok_g, gid = pcall(GameUI.blip, {
        coords = { x = x, y = y, z = z },
        style = style,
        color = COLOR_MISSION_BLUE,
        scale = 1.15,
        text = "Contract Target",
    })
    local id: number? = if ok_g and type(gid) == "number" and gid ~= 0 then gid else nil
    if id ~= nil then
        active_gameui_blip = id
    else
        id = tracker:add_coord_blip(x, y, z, {
            style = style,
            color = COLOR_MISSION_BLUE,
            scale = 1.15,
            gps_slot = GPS_SLOT,
            gps_color = COLOR_MISSION_BLUE,
        })
    end
    tracker:start_gps_route(GPS_SLOT, x, y, z, { color = COLOR_MISSION_BLUE, entity = entity })
    if id ~= nil and has_native("MAP::_PLAYER_ADD_ROUTE_TO_BLIP") then
        pcall(vise.native.call, "MAP::_PLAYER_ADD_ROUTE_TO_BLIP", "i32->", id)
    end
    return id
end

local function payout_buckme(amount: number)
    local ok = false
    if has_native("VISE::_ADD_CASH") then
        local call_ok = pcall(vise.native.call, "VISE::_ADD_CASH", "u32,i64->i64", FLEECA_WALLET_BUCKET, amount)
        ok = call_ok
    end
    if not ok then
        pcall(vise.events.emit, "fruitbowl:cmd", { cmd = "fleeca_add", bucket = "wallet", amount = amount })
    end
end

local function finish_contract(passed: boolean, reason: string)
    local c = ACTIVE
    if c == nil then return end
    clear_nav()
    emit_tether("")
    emit_target_sync(nil, nil, "", false)
    emit_hud(false, "", "", 0, false)
    ACTIVE = nil

        if passed then
        COMPLETED_COUNT += 1
        payout_buckme(c.reward)
        local m = format_money(c.reward)
        emit_sfx("vcos-mission-complete.mp3")
        emit_activity("+" .. m, c.title)
        show_native_notice("pass", "Contract Completed", "Earned " .. m)
        log(string.format("PASSED: %s — +%s deposited to BuckMe", c.title, m))
    else
        emit_sfx("vcos-mission-failed.mp3")
        emit_activity("Failed", c.title)
        show_native_notice("fail", "Contract Failed", reason)
        log(string.format("FAILED: %s — %s", c.title, reason))
    end
end

function ZeroDay.abort()
    if ACTIVE ~= nil then
        finish_contract(false, "Contract aborted")
    else
        clear_nav()
        emit_tether("")
        emit_hud(false, "", "", 0, false)
    end
end

function ZeroDay.is_active(): boolean
    return ACTIVE ~= nil
end

function ZeroDay.start(kind: string): boolean
    if not vise.native.available() then
        show_native_notice("info", "ZeroDay", "Wait until loaded in-game to start a contract.")
        return false
    end
    if ACTIVE ~= nil then
        clear_nav()
        emit_tether("")
        ACTIVE = nil
    end

    local me = ViseHelpers.player_ped()
    if me == nil then return false end
    local ok_p, px, py, pz = entity_coords(me)
    if not ok_p then return false end

    local is_veh = (kind == "tail_track")
    local target_ent: string? = nil
    local td, tx, ty, tz = 0.0, px, py, pz
    if is_veh then
        target_ent, td, tx, ty, tz = pick_furthest_veh(me, px, py, pz)
    else
        target_ent, td, tx, ty, tz = pick_furthest_ped(me, px, py, pz)
    end
    if target_ent == nil then
        show_native_notice("fail", "ZeroDay", if is_veh then "No target vehicle nearby." else "No valid human target nearby.")
        return false
    end

    -- Detect actual ped gender via PED::IS_PED_MALE so male/female names always match!
    local is_male = true
    if not is_veh and has_native("PED::IS_PED_MALE") then
        local ok_m, m_res = pcall(vise.native.call, "PED::IS_PED_MALE", "h->b", target_ent)
        if ok_m and type(m_res) == "boolean" then is_male = m_res end
    end
    local prof = make_profile(kind, is_male)

    local title = "Hack Credentials"
    local duration = 6.0
    local reward = rand_payout(1800, 3400)
    local obj_txt = string.format("Find and hack %s (%dm)", prof.name, math.floor(td))
    local hint_txt = "Follow Blue GPS -> Open vcOS and press [X] to hack"

    if kind == "tail_track" then
        title = "Sabotage a Vehicle"
        duration = 1.0
        reward = rand_payout(3200, 5000)
        obj_txt = string.format("Find and destroy %s (%dm)", prof.name, math.floor(td))
        hint_txt = "Follow pink dot -> Destroy the vehicle any way you see fit"
    elseif kind == "fixer_takedown" then
        title = "Eliminate a Target"
        duration = 1.0
        reward = rand_payout(2800, 4600)
        obj_txt = string.format("Eliminate %s (%dm)", prof.name, math.floor(td))
        hint_txt = "Follow Blue GPS -> Eliminate target (Shock Phone won't suffice)"
    end

    local bid = attach_target_marker(target_ent, tx, ty, tz, is_veh)
    ACTIVE = {
        kind = kind,
        title = title,
        profile = prof,
        phase = "approach",
        reward = reward,
        entity = target_ent,
        is_veh = is_veh,
        blip_id = bid,
        origin_x = tx,
        origin_y = ty,
        origin_z = tz,
        last_gps_x = tx,
        last_gps_y = ty,
        hack_started = false,
        veh_sabotaged = false,
        progress = 0.0,
        duration = duration,
        clock = 0.0,
        hud_accum = 1.0,
        oor_elapsed = 0.0,
        last_tether = "",
    }
    emit_target_sync(target_ent, prof, kind, false)
    emit_hud(true, obj_txt, hint_txt, 0, false, "info", "Contract Started: " .. title)
    pcall(function() GameUI.hud.show("toast", "Contract Started", title) end)
    log(string.format("STARTED %s -> %s (%.0fm away, %s)", title, prof.name, td, format_money(reward)))
    return true
end

function ZeroDay.tick(dt: number)
    tracker:tick()
    local c = ACTIVE
    if c == nil then return end
    if not vise.native.available() then return end

    local me = ViseHelpers.player_ped()
    if me == nil then return end
    if ped_is_dead_or_down(me) then
        finish_contract(false, "You were wasted")
        return
    end

    local ok_p, px, py, pz = entity_coords(me)
    if not ok_p then return end

    c.clock += dt
    c.hud_accum += dt

    if c.phase == "escape" then
        -- For Sabotage a Vehicle, phase "escape" is Part 2: DESTROY the vehicle!
        if c.kind == "tail_track" then
            local ent = c.entity
            local destroyed = not entity_exists(ent)
            if not destroyed and has_native("ENTITY::IS_ENTITY_DEAD") then
                local okd, dflag = pcall(vise.native.call, "ENTITY::IS_ENTITY_DEAD", "h,b->b", ent, false)
                if okd and dflag == true then destroyed = true end
            end
            if not destroyed and has_native("VEHICLE::GET_VEHICLE_ENGINE_HEALTH") then
                local okh, eh = pcall(vise.native.call, "VEHICLE::GET_VEHICLE_ENGINE_HEALTH", "h->f32", ent)
                if okh and type(eh) == "number" and eh <= 0.0 then destroyed = true end
            end
            if destroyed then
                finish_contract(true, "Target vehicle destroyed")
                return
            end
            local ok_t, tx, ty, tz = entity_coords(ent)
            if ok_t and c.blip_id ~= nil and has_native("MAP::SET_BLIP_COORDS") then
                pcall(vise.native.call, "MAP::SET_BLIP_COORDS", "i32,v3->b", c.blip_id, tx, ty, tz)
            end
            if c.hud_accum >= 0.15 then
                c.hud_accum = 0.0
                emit_hud(true, "Destroy " .. c.profile.name .. "!", "Blow it up or burn it to complete the contract", 90, false)
            end
            return
        end
        local d_home = WorldNav.dist3d(px, py, pz, c.origin_x, c.origin_y, c.origin_z)
        local target_d = 95.0
        local pct = math.clamp((d_home / target_d) * 100.0, 0, 100)
        if d_home >= target_d then
            finish_contract(true, "Escaped the area")
            return
        end
        if c.hud_accum >= 0.15 then
            c.hud_accum = 0.0
            emit_hud(true, "Leave the area", string.format("%dm left to clear the area", math.max(1, math.floor(target_d - d_home))), pct, false)
        end
        return
    end

    local ent = c.entity
    if not entity_exists(ent) then
        finish_contract(false, "Target escaped the area")
        return
    end
    local ok_t, tx, ty, tz = entity_coords(ent)
    if not ok_t then
        finish_contract(false, "Lost target signal")
        return
    end
    local d = WorldNav.dist3d(px, py, pz, tx, ty, tz)
    if d > 280.0 then
        finish_contract(false, "Target got away")
        return
    end

    -- Keep minimap target blip locked to the moving target EVERY TICK (60fps, NEVER freezes!)
    if c.blip_id ~= nil and has_native("MAP::SET_BLIP_COORDS") then
        pcall(vise.native.call, "MAP::SET_BLIP_COORDS", "i32,v3->b", c.blip_id, tx, ty, tz)
    end

    -- Only refresh GPS route if target moved > 35m (prevents GPS flashing!)
    if WorldNav.dist2d(tx, ty, c.last_gps_x, c.last_gps_y) > 35.0 then
        c.last_gps_x, c.last_gps_y = tx, ty
        tracker:start_gps_route(GPS_SLOT, tx, ty, tz, { color = COLOR_MISSION_BLUE, entity = ent })
    end

    -- Sabotage a Vehicle (single-stage: Find and destroy the vehicle any way you see fit!)
    if c.kind == "tail_track" then
        local destroyed = false
        if has_native("ENTITY::IS_ENTITY_DEAD") then
            local okd, dflag = pcall(vise.native.call, "ENTITY::IS_ENTITY_DEAD", "h,b->b", ent, false)
            if okd and dflag == true then destroyed = true end
        end
        if not destroyed and has_native("VEHICLE::GET_VEHICLE_ENGINE_HEALTH") then
            local okh, eh = pcall(vise.native.call, "VEHICLE::GET_VEHICLE_ENGINE_HEALTH", "h->f32", ent)
            if okh and type(eh) == "number" and eh <= 0.0 then destroyed = true end
        end
        if destroyed then
            finish_contract(true, "Target vehicle destroyed")
            return
        end
        local my_veh = ViseHelpers.current_vehicle(me)
        local in_target_veh = (my_veh ~= nil and my_veh == ent)
        if in_target_veh then
            -- Stop GPS route while player is inside the target vehicle (never route back to where you found it!)
            tracker:stop_gps_route(GPS_SLOT)
            if c.hud_accum >= 0.15 then
                c.hud_accum = 0.0
                emit_hud(true, "Destroy " .. c.profile.name .. "!", "Bail out and blow it up or burn it", 50, false)
            end
        else
            -- Keep pink blip & GPS route tracking the vehicle live while not inside it!
            if WorldNav.dist2d(tx, ty, c.last_gps_x, c.last_gps_y) > 25.0 then
                c.last_gps_x, c.last_gps_y = tx, ty
                tracker:start_gps_route(GPS_SLOT, tx, ty, tz, { color = COLOR_MISSION_BLUE, entity = ent })
            end
            if c.hud_accum >= 0.15 then
                c.hud_accum = 0.0
                emit_hud(true, string.format("Find and destroy %s (%dm)", c.profile.name, math.floor(d)), "Destroy the vehicle any way you see fit", 0, false)
            end
        end
        return
    end

    -- Enforcer Takedown: must eliminate/KO (profile stays consistent into "Leave the area"!)
    if c.kind == "fixer_takedown" then
        if ped_is_dead_or_down(ent) then
            c.origin_x, c.origin_y, c.origin_z = tx, ty, tz
            c.phase = "escape"
            clear_nav()
            log("PHASE -> LEAVE THE AREA (Enforcer eliminated)")
            return
        end
        if c.hud_accum >= 0.15 then
            c.hud_accum = 0.0
            emit_hud(true, string.format("Take down %s (%dm)", c.profile.name, math.floor(d)), "Eliminate target (Shock Phone won't complete it)", 0, false)
        end
        return
    end

    -- Credential Breach: manual [X] Hack Credentials -> Blue/Red AOE circle -> Leave the area (profile stays consistent!)
    if ped_is_dead_or_down(ent) then
        finish_contract(false, "Target died before data extraction")
        return
    end

    local max_r = 16.0
    if not c.hack_started then
        if c.last_tether ~= "" then
            c.last_tether = ""
            emit_tether("")
        end
        if c.hud_accum >= 0.15 then
            c.hud_accum = 0.0
            local hint = if d <= max_r then "Open vcOS and press [X] to hack credentials" else string.format("Approach within %dm, then open vcOS to hack", math.floor(max_r))
            emit_hud(true, string.format("Find and hack %s (%dm)", c.profile.name, math.floor(d)), hint, 0, false)
        end
        return
    end

    local in_range = d <= max_r
    local tether_col = if in_range then "blue" else "red"
    if c.last_tether ~= tether_col then
        c.last_tether = tether_col
        emit_tether(tether_col)
    end

    if in_range then
        c.oor_elapsed = 0.0
        c.progress = math.min(c.duration, c.progress + dt)
        local pct = (c.progress / c.duration) * 100.0
        if c.progress >= c.duration then
            c.origin_x, c.origin_y, c.origin_z = tx, ty, tz
            c.phase = "escape"
            clear_nav()
            emit_tether("")
            -- Keep emit_target_sync active until finish_contract so target profile stays consistent!
            emit_target_sync(ent, c.profile, c.kind, false)
            log("PHASE -> LEAVE THE AREA (Credentials stolen)")
            return
        end
        if c.hud_accum >= 0.12 then
            c.hud_accum = 0.0
            emit_hud(true, "Hacking credentials from " .. c.profile.name .. "...", string.format("Stay inside the blue ring (%.0f%%)", pct), pct, false)
        end
    else
        c.oor_elapsed += dt
        local left = math.max(0.0, 5.0 - c.oor_elapsed)
        if c.oor_elapsed >= 5.0 then
            finish_contract(false, "Signal lost — stayed out of range")
            return
        end
        if c.hud_accum >= 0.12 then
            c.hud_accum = 0.0
            emit_hud(true, "OUT OF RANGE — Return to ring!", string.format("Signal drops in %.1fs (%dm / %dm)", left, math.floor(d), math.floor(max_r)), (c.progress / c.duration) * 100.0, true)
        end
    end
end

function ZeroDay.cleanup()
    clear_nav()
    emit_tether("")
    emit_target_sync(nil, nil, "", false)
    emit_hud(false, "", "", 0, false)
    ACTIVE = nil
end

return ZeroDay
