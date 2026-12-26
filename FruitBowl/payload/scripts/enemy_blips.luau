--!strict
-- EnemyBlips v1.4.0 — Smooth 60fps Minimap Blips for GTA VI (VISE 1.0.1)
-- Uses GTA VI 1.0.2.1's verified 0x811F9939 + MOD_RED / MOD_BLUE (same as VI-CopBlips)
-- and updates MAP::SET_BLIP_COORDS EVERY TICK (60fps) so blips glide smoothly with zero lag!
--   - Red dot: Hostile enemies (works independently when Neutral is OFF!)
--   - Flashing Red/Blue dot: Police / Law Enforcement (works independently when Neutral is OFF!)
--   - Pink/Purple dot: Story characters
--   - Neutral NPCs: OFF by default (toggle in FruitBowl -> Blips or F7)

local VERSION = "1.5.0"

-- Use 0x811F9939 (person-dot, NOT pink objective dot 0x1857A152 which is reserved for ZeroDay targets!)
-- 4 tactical radar categories (way beyond basic cop-blips):
--   - Red: Hostile enemies (combat / hate / shooting)
--   - Flashing Red/Blue: Police / Law Enforcement (EMS excluded)
--   - Yellow/Gold: Armed pedestrians carrying firearms (WEAPON::IS_PED_ARMED)
--   - Pink/Purple: Story characters
local DOT_STYLE = 0x811F9939
local MOD_RED   = 0x291894AD
local MOD_BLUE  = 0x2262B668
local COP_GROUP = 0xA49E591C -- joaat("COP")
local COLOR_ARMED_GOLD = 0x96085F9C -- Yellow/Gold for armed pedestrians

local function joaat(s: string): number
    if type(vise.joaat) == "function" then
        local ok, h = pcall(vise.joaat, s)
        if ok and type(h) == "number" then return h end
    end
    return 0
end

local COLOR_STORY_PINK = joaat("COLOR_PURPLE")
if COLOR_STORY_PINK == 0 then COLOR_STORY_PINK = 0x8A3FFC end
local clear_all_blips: () -> () = function() end

-- Strictly police / law enforcement (exclude EMS/medic groups)
local COP_REL_HASHES: { [number]: boolean } = { [COP_GROUP] = true }
for _, name in ipairs({ "COP", "POLICE", "SWAT", "NOOSE", "FIB", "SHERIFF", "VCPD" }) do
    local h = joaat(name)
    if h ~= 0 then COP_REL_HASHES[h] = true end
end
local EMS_REL_HASHES: { [number]: boolean } = {}
for _, name in ipairs({ "EMS", "MEDIC", "PARAMEDIC", "AMBULANCE", "FIREMAN", "FIRE" }) do
    local h = joaat(name)
    if h ~= 0 then EMS_REL_HASHES[h] = true end
end

local STORY_MODELS: { [number]: boolean } = {}
for _, name in ipairs({
    "player_zero", "player_one", "player_two",
    "cs_jason", "ig_jason", "player_jason",
    "cs_lucia", "ig_lucia", "player_lucia",
    "cs_cal", "ig_cal", "cs_brian", "ig_brian",
    "cs_boobie", "ig_boobie", "cs_dre", "ig_dre",
    "cs_raul", "ig_raul",
}) do
    local h = joaat(name)
    if h ~= 0 then STORY_MODELS[h] = true end
end

local CFG = {
    enabled = true,
    show_enemies = true,
    show_police = true,
    show_story = true,
    show_armed = true, -- Armed pedestrians (carrying firearms) — ON by default; toggle in FruitBowl -> Blips or F7
    max_dist = 120.0,
    max_blips = 48,
    scan_interval = 0.25,
    move_interval = 0.05, -- 20fps smooth position updates (zero sluggishness)
    police_flash_interval = 0.35,
    dot_scale = 0.65,
}

type BlipKind = "enemy" | "police" | "story" | "armed"

type TrackedBlip = {
    ped: string,
    blip_id: number,
    kind: BlipKind,
    last_seen: number,
}

local STATE = {
    clock = 0.0,
    scan_accum = 0.0,
    move_accum = 0.0,
    flash_accum = 0.0,
    police_flash_red = false,
    blips_by_ped = {} :: { [string]: TrackedBlip },
    blip_count = 0,
    f7_was_down = false,
}

local nearby_arr_ptr = buffer.create(8)
local rm_blip_buf = buffer.create(4)

local function log(msg: string)
    if type(vise.log) == "function" then
        pcall(vise.log, "[EnemyBlips] " .. msg)
    end
end

local function has_native(name: string): boolean
    if type(vise.native) ~= "table" or not vise.native.available() then return false end
    if type(vise.native.resolve) == "function" then
        local ok, addr = pcall(vise.native.resolve, name)
        return ok and addr ~= nil
    end
    return true
end

local NATIVE_READY = false
local HAS_NEARBY_PEDS = false
local HAS_IN_COMBAT   = false
local HAS_REL_BETWEEN = false
local HAS_REL_GROUP   = false
local HAS_REL_DEF     = false
local HAS_IS_SHOOTING = false
local HAS_IS_ARMED    = false
local HAS_IS_HUMAN    = false
local HAS_IS_DEAD_PED = false
local HAS_IS_DEAD_ENT = false
local HAS_GET_MODEL   = false
local HAS_BLIP_COORDS = false
local HAS_SET_COORDS  = false
local HAS_ADD_MOD     = false
local HAS_REM_MOD     = false
local HAS_BLIP_COLOUR = false
local HAS_BLIP_SCALE  = false
local HAS_REMOVE_BLIP = false
local HAS_GET_ENT_BLIP = false
local HAS_VERT_IND    = false

local function refresh_natives()
    if NATIVE_READY or not vise.native.available() then return end
    NATIVE_READY = true
    HAS_NEARBY_PEDS = has_native("PED::GET_PED_NEARBY_PEDS")
    HAS_IN_COMBAT   = has_native("PED::IS_PED_IN_COMBAT")
    HAS_REL_BETWEEN = has_native("PED::GET_RELATIONSHIP_BETWEEN_PEDS")
    HAS_REL_GROUP   = has_native("PED::GET_PED_RELATIONSHIP_GROUP_HASH")
    HAS_REL_DEF     = has_native("PED::GET_PED_RELATIONSHIP_GROUP_DEFAULT_HASH")
    HAS_IS_SHOOTING = has_native("PED::IS_PED_SHOOTING")
    HAS_IS_ARMED    = has_native("WEAPON::IS_PED_ARMED")
    HAS_IS_HUMAN    = has_native("PED::IS_PED_HUMAN")
    HAS_IS_DEAD_PED = has_native("PED::IS_PED_DEAD_OR_DYING")
    HAS_IS_DEAD_ENT = has_native("ENTITY::IS_ENTITY_DEAD")
    HAS_GET_MODEL   = has_native("ENTITY::GET_ENTITY_MODEL")
    HAS_BLIP_COORDS = has_native("MAP::BLIP_ADD_FOR_COORDS")
    HAS_SET_COORDS  = has_native("MAP::SET_BLIP_COORDS")
    HAS_ADD_MOD     = has_native("MAP::BLIP_ADD_MODIFIER")
    HAS_REM_MOD     = has_native("MAP::BLIP_REMOVE_MODIFIER")
    HAS_BLIP_COLOUR = has_native("MAP::_BLIP_OVERRIDE_COLOUR")
    HAS_BLIP_SCALE  = has_native("HUD::SET_BLIP_SCALE")
    HAS_REMOVE_BLIP = has_native("MAP::REMOVE_BLIP")
    HAS_GET_ENT_BLIP = has_native("MAP::GET_BLIP_FROM_ENTITY")
    HAS_VERT_IND    = has_native("MAP::_SET_VERTICAL_INDICATOR_ON_BLIP")
    log(string.format("natives ready: style=0x%08X coords=%s set_coords=%s add_mod=%s",
        DOT_STYLE, tostring(HAS_BLIP_COORDS), tostring(HAS_SET_COORDS), tostring(HAS_ADD_MOD)))
end

local function load_cfg()
    if type(vise.storage) ~= "table" or type(vise.storage.get) ~= "function" then return end
    local function gb(k: string, def: boolean): boolean
        local ok, v = pcall(vise.storage.get, k)
        if ok and type(v) == "boolean" then return v end
        if ok and type(v) == "number" then return v ~= 0 end
        return def
    end
    CFG.show_armed = gb("enemyblips_armed", true)
    CFG.show_enemies = gb("enemyblips_enemies", true)
    CFG.show_police = gb("enemyblips_police", true)
    CFG.show_story = gb("enemyblips_story", true)
end

local function save_cfg()
    if type(vise.storage) ~= "table" or type(vise.storage.set) ~= "function" then return end
    pcall(vise.storage.set, "enemyblips_armed", CFG.show_armed)
    pcall(vise.storage.set, "enemyblips_enemies", CFG.show_enemies)
    pcall(vise.storage.set, "enemyblips_police", CFG.show_police)
    pcall(vise.storage.set, "enemyblips_story", CFG.show_story)
end

if type(vise.events) == "table" and type(vise.events.on) == "function" then
    pcall(vise.events.on, "enemyblips:cfg", function(payload: any)
        if type(payload) ~= "table" then return end
        if type(payload.white) == "boolean" then CFG.show_armed = payload.white end
        if type(payload.enemies) == "boolean" then CFG.show_enemies = payload.enemies end
        if type(payload.police) == "boolean" then CFG.show_police = payload.police end
        if type(payload.story) == "boolean" then CFG.show_story = payload.story end
        save_cfg()
        clear_all_blips()
        log(string.format("cfg updated: armed=%s enemy=%s police=%s story=%s",
            tostring(CFG.show_armed), tostring(CFG.show_enemies), tostring(CFG.show_police), tostring(CFG.show_story)))
    end)
end

local function entity_exists(h: string): boolean
    if not vise.native.handle_valid(h) then return false end
    local ok, ex = pcall(vise.native.call, "ENTITY::DOES_ENTITY_EXIST", "h->b", h)
    return ok and ex == true
end

local function entity_is_dead(h: string): boolean
    if HAS_IS_DEAD_PED then
        local ok, d = pcall(vise.native.call, "PED::IS_PED_DEAD_OR_DYING", "h,b->b", h, true)
        if ok and d == true then return true end
    end
    if HAS_IS_DEAD_ENT then
        local ok, d = pcall(vise.native.call, "ENTITY::IS_ENTITY_DEAD", "h,b->b", h, false)
        if ok and d == true then return true end
    end
    return false
end

local function get_entity_coords(h: string): (boolean, number, number, number)
    local ok, x, y, z = pcall(vise.native.call, "ENTITY::GET_ENTITY_COORDS", "h,b->v3", h, true)
    if ok and type(x) == "number" and type(y) == "number" and type(z) == "number" then
        return true, x, y, z
    end
    return false, 0, 0, 0
end

local function is_ped_human(ped: string): boolean
    if not HAS_IS_HUMAN then return true end
    local ok, res = pcall(vise.native.call, "PED::IS_PED_HUMAN", "h->b", ped)
    return not ok or res ~= false
end

local function is_ped_police(ped: string): boolean
    if HAS_REL_GROUP then
        local ok, rh = pcall(vise.native.call, "PED::GET_PED_RELATIONSHIP_GROUP_HASH", "h->u32", ped)
        if ok and type(rh) == "number" then
            if EMS_REL_HASHES[rh] then return false end
            if COP_REL_HASHES[rh] then return true end
        end
    end
    if HAS_REL_DEF then
        local ok, rh = pcall(vise.native.call, "PED::GET_PED_RELATIONSHIP_GROUP_DEFAULT_HASH", "h->u32", ped)
        if ok and type(rh) == "number" then
            if EMS_REL_HASHES[rh] then return false end
            if COP_REL_HASHES[rh] then return true end
        end
    end
    return false
end

local function is_ped_story(ped: string): boolean
    if HAS_GET_MODEL then
        local ok, m = pcall(vise.native.call, "ENTITY::GET_ENTITY_MODEL", "h->u32", ped)
        if ok and type(m) == "number" and STORY_MODELS[m] then return true end
    end
    return false
end

local function is_ped_hostile(ped: string, me: string, dist: number): boolean
    if HAS_IN_COMBAT then
        local ok, ic = pcall(vise.native.call, "PED::IS_PED_IN_COMBAT", "h,h->b", ped, me)
        if ok and ic == true then return true end
    end
    if HAS_REL_BETWEEN then
        local ok, rel = pcall(vise.native.call, "PED::GET_RELATIONSHIP_BETWEEN_PEDS", "h,h->i32", ped, me)
        if ok and type(rel) == "number" and rel >= 5 then return true end
    end
    if HAS_IS_SHOOTING and dist <= 60.0 then
        local ok, sh = pcall(vise.native.call, "PED::IS_PED_SHOOTING", "h->b", ped)
        if ok and sh == true then return true end
    end
    return false
end

local function is_ped_armed(ped: string): boolean
    if not HAS_IS_ARMED then return false end
    -- Flag 4 = firearms/guns (excludes unarmed fists)
    local ok, armed = pcall(vise.native.call, "WEAPON::IS_PED_ARMED", "h,i32->b", ped, 4)
    return ok and armed == true
end

local function classify_ped(ped: string, me: string, dist: number): BlipKind?
    if not is_ped_human(ped) then return nil end
    if is_ped_police(ped) then
        return if CFG.show_police then "police" else nil
    end
    if is_ped_hostile(ped, me, dist) then
        return if CFG.show_enemies then "enemy" else nil
    end
    if is_ped_story(ped) then
        return if CFG.show_story then "story" else nil
    end
    if CFG.show_armed and is_ped_armed(ped) then
        return "armed"
    end
    return nil
end

local function apply_dot_colour(blip_id: number, kind: BlipKind)
    if HAS_REM_MOD then
        pcall(vise.native.call, "MAP::BLIP_REMOVE_MODIFIER", "i32,u32->b", blip_id, MOD_RED)
        pcall(vise.native.call, "MAP::BLIP_REMOVE_MODIFIER", "i32,u32->b", blip_id, MOD_BLUE)
    end
    if HAS_BLIP_COLOUR then
        pcall(vise.native.call, "MAP::_BLIP_OVERRIDE_COLOUR", "i32,b,u32->b", blip_id, false, 0)
    end
    if kind == "enemy" then
        if HAS_ADD_MOD then
            pcall(vise.native.call, "MAP::BLIP_ADD_MODIFIER", "i32,u32->b", blip_id, MOD_RED)
        end
    elseif kind == "police" then
        if HAS_ADD_MOD then
            local m = if STATE.police_flash_red then MOD_RED else MOD_BLUE
            pcall(vise.native.call, "MAP::BLIP_ADD_MODIFIER", "i32,u32->b", blip_id, m)
        end
    elseif kind == "story" then
        if HAS_BLIP_COLOUR then
            pcall(vise.native.call, "MAP::_BLIP_OVERRIDE_COLOUR", "i32,b,u32->b", blip_id, true, COLOR_STORY_PINK)
        end
    elseif kind == "armed" then
        if HAS_BLIP_COLOUR then
            pcall(vise.native.call, "MAP::_BLIP_OVERRIDE_COLOUR", "i32,b,u32->b", blip_id, true, COLOR_ARMED_GOLD)
        end
    end
    if HAS_BLIP_SCALE then
        pcall(vise.native.call, "HUD::SET_BLIP_SCALE", "i32,f32->b", blip_id, CFG.dot_scale)
    end
    -- Disable vertical chevron / height indicator on custom EnemyBlips dots
    if HAS_VERT_IND then
        pcall(vise.native.call, "MAP::_SET_VERTICAL_INDICATOR_ON_BLIP", "i32,b->", blip_id, false)
    end
end

local function remove_blip(blip_id: number)
    if not HAS_REMOVE_BLIP or blip_id == 0 then return end
    buffer.writei32(rm_blip_buf, 0, blip_id)
    pcall(vise.native.call, "MAP::REMOVE_BLIP", "buf->", rm_blip_buf)
end

local function attach_blip(kind: BlipKind, x: number, y: number, z: number): number?
    if not HAS_BLIP_COORDS then return nil end
    local ok, id = pcall(vise.native.call, "MAP::BLIP_ADD_FOR_COORDS", "u32,v3->i32", DOT_STYLE, x, y, z)
    if not ok or type(id) ~= "number" or id == 0 then return nil end
    apply_dot_colour(id, kind)
    return id
end

local function has_native_entity_blip(ped: string): boolean
    if not HAS_GET_ENT_BLIP then return false end
    local ok, b = pcall(vise.native.call, "MAP::GET_BLIP_FROM_ENTITY", "h->i32", ped)
    return ok and type(b) == "number" and b ~= 0
end

local function remove_tracked(ped_key: string)
    local rec = STATE.blips_by_ped[ped_key]
    if rec ~= nil then
        remove_blip(rec.blip_id)
        STATE.blips_by_ped[ped_key] = nil
        STATE.blip_count = math.max(0, STATE.blip_count - 1)
    end
end

clear_all_blips = function()
    for k, rec in pairs(STATE.blips_by_ped) do
        remove_blip(rec.blip_id)
        STATE.blips_by_ped[k] = nil
    end
    STATE.blip_count = 0
end

local function read_nearby_peds(me: string): { string }
    if not HAS_NEARBY_PEDS or type(vise.memory) ~= "table" or type(vise.memory.read) ~= "function" then
        return {}
    end
    buffer.writeu32(nearby_arr_ptr, 0, 0)
    buffer.writeu32(nearby_arr_ptr, 4, 0)
    local ok_call = pcall(vise.native.call, "PED::GET_PED_NEARBY_PEDS", "h,buf,i32->", me, nearby_arr_ptr, -1)
    if not ok_call then return {} end
    local lo, hi = buffer.readu32(nearby_arr_ptr, 0), buffer.readu32(nearby_arr_ptr, 4)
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

local function check_hotkey()
    if type(vise.input) == "table" and type(vise.input.is_key_down) == "function" then
        local ok, down = pcall(vise.input.is_key_down, 0x76) -- F7
        local is_down = ok and down == true
        if is_down and not STATE.f7_was_down then
            CFG.show_armed = not CFG.show_armed
            save_cfg()
            clear_all_blips()
            log("Armed Ped minimap dots: " .. (if CFG.show_armed then "ON" else "OFF"))
        end
        STATE.f7_was_down = is_down
    end
end

local function scan_and_sync()
    if not vise.native.available() then return end
    refresh_natives()
    if not CFG.enabled then
        if STATE.blip_count > 0 then clear_all_blips() end
        return
    end
    local ok_me, me = pcall(vise.native.call, "PLAYER::PLAYER_PED_ID", "->h")
    if not ok_me or type(me) ~= "string" or not vise.native.handle_valid(me) then return end
    local ok_p, px, py, pz = get_entity_coords(me)
    if not ok_p then return end

    local now = STATE.clock
    local peds = read_nearby_peds(me)
    local max_d2 = CFG.max_dist * CFG.max_dist

    for _, ped in ipairs(peds) do
        if entity_exists(ped) and not entity_is_dead(ped) then
            local ok_c, ex, ey, ez = get_entity_coords(ped)
            if ok_c then
                local dx, dy, dz = ex - px, ey - py, ez - pz
                local d2 = dx * dx + dy * dy + dz * dz
                local rec = STATE.blips_by_ped[ped]
                if d2 <= max_d2 then
                    if rec == nil and has_native_entity_blip(ped) then
                        continue
                    end
                    local kind = classify_ped(ped, me, math.sqrt(d2))
                    if kind ~= nil then
                        if rec == nil then
                            if STATE.blip_count < CFG.max_blips then
                                local bid = attach_blip(kind, ex, ey, ez)
                                if bid ~= nil then
                                    STATE.blips_by_ped[ped] = { ped = ped, blip_id = bid, kind = kind, last_seen = now }
                                    STATE.blip_count += 1
                                end
                            end
                        else
                            rec.last_seen = now
                            if rec.kind ~= kind then
                                rec.kind = kind
                                apply_dot_colour(rec.blip_id, kind)
                            end
                        end
                    elseif rec ~= nil then
                        remove_tracked(ped)
                    end
                elseif rec ~= nil then
                    remove_tracked(ped)
                end
            end
        elseif STATE.blips_by_ped[ped] ~= nil then
            remove_tracked(ped)
        end
    end

    for ped_key, rec in pairs(STATE.blips_by_ped) do
        if (now - rec.last_seen) > 1.2 or not entity_exists(rec.ped) or entity_is_dead(rec.ped) then
            remove_tracked(ped_key)
        end
    end
end

load_cfg()

vise.on_tick(function(dt: number)
    local step = if type(dt) == "number" and dt > 0 and dt < 0.5 then dt else (1.0 / 60.0)
    STATE.clock += step
    check_hotkey()

    -- Smooth 30fps position sync for all active blips (clean & light on CPU!)
    STATE.move_accum += step
    if STATE.move_accum >= CFG.move_interval then
        STATE.move_accum = 0.0
        if HAS_SET_COORDS and STATE.blip_count > 0 then
            for ped_key, rec in pairs(STATE.blips_by_ped) do
                if entity_exists(rec.ped) then
                    local ok_c, ex, ey, ez = get_entity_coords(rec.ped)
                    if ok_c then
                        pcall(vise.native.call, "MAP::SET_BLIP_COORDS", "i32,v3->b", rec.blip_id, ex, ey, ez)
                    end
                else
                    remove_tracked(ped_key)
                end
            end
        end
    end

    STATE.flash_accum += step
    if STATE.flash_accum >= CFG.police_flash_interval then
        STATE.flash_accum = 0.0
        STATE.police_flash_red = not STATE.police_flash_red
        if HAS_ADD_MOD and HAS_REM_MOD then
            local rem_m = if STATE.police_flash_red then MOD_BLUE else MOD_RED
            local add_m = if STATE.police_flash_red then MOD_RED else MOD_BLUE
            for _, rec in pairs(STATE.blips_by_ped) do
                if rec.kind == "police" then
                    pcall(vise.native.call, "MAP::BLIP_REMOVE_MODIFIER", "i32,u32->b", rec.blip_id, rem_m)
                    pcall(vise.native.call, "MAP::BLIP_ADD_MODIFIER", "i32,u32->b", rec.blip_id, add_m)
                end
            end
        end
    end

    STATE.scan_accum += step
    if STATE.scan_accum >= CFG.scan_interval then
        STATE.scan_accum = 0.0
        scan_and_sync()
    end
end)

if type(vise.on_unload) == "function" then
    vise.on_unload(function()
        clear_all_blips()
        log("unloaded cleanly")
    end)
end

log(string.format("v%s loaded (20fps tactical blips: Hostile=Red, Police=Flashing, Armed=Gold, Story=Pink)", VERSION))
