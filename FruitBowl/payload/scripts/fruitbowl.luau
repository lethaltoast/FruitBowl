--!strict
-- FruitBowl v1.1.0 — Native 3D iFruit Hub, Dynamic Home Pinning (up to 2), & 100% Binary-Verified GTA VI 1.0.2.1 VISE Bridge
-- Registers ONLY 1 base Home Grid icon (FruitBowl on slot 12) so other mods keep free slots.
-- Users can pin up to 2 apps from PIN_META directly onto Jason/Lucia's 3D iFruit Home Screen (slots 13-14).

local GameUI = require("game_ui")
local PhoneApp = require("phone_app")
local ViseHelpers = require("vise_helpers")

-- ============================================================================
-- Constants & App Metadata
-- ============================================================================

local WEAPON_LOADOUT_POLICE = 0xADBC0C67
local WEAPON_LOADOUT_REASON = 0x066532DD

local HOP_DURATION = 0.38
local HOP_V0 = 12.6 -- m/s initial upward velocity (0.5 * v0 * 0.38 = ~2.39m smooth ease-out arc)
local HOP_G = HOP_V0 / HOP_DURATION

local WANTED_CLEAR_DURATION = 1.5

local PIN_META: { [string]: { label: string, icon: string } } = {
    companion = { label = "Companion", icon = "fruitbowl_icons/companion_icon.png" },
    botfly = { label = "Botfly", icon = "fruitbowl_icons/botfly_icon.png" },
    gaymo = { label = "Gaymo", icon = "fruitbowl_icons/gaymo_icon.png" },
    enki = { label = "Enki", icon = "fruitbowl_icons/enki_icon.png" },
    ricer = { label = "Ricer", icon = "fruitbowl_icons/ricer_icon.png" },
    matcha = { label = "Matcha", icon = "fruitbowl_icons/matcha_icon.png" },
    ammu = { label = "Ammu-Nation", icon = "fruitbowl_icons/ammu_icon.png" },
}

-- ============================================================================
-- Runtime State
-- ============================================================================

local store_home_id: number? = nil
local pinned_home_ids: { number } = {}
local base_registered = false
local retry_timer = 0.0
local pending_pins: { pin1: string?, pin2: string? }? = nil

-- Matcha toggles & wanted-clear suppression window
local matcha_stamina_on = false
local matcha_no_ragdoll_on = false
local matcha_never_drown_on = false
local matcha_one_punch_on = false
local wanted_clear_timer = 0.0

-- Ammu-Nation toggles
local inf_ammo_on = false
local exp_ammo_on = false
local fire_ammo_on = false
local ammu_dmg_5x_on = false
local ammu_no_crits_on = false

-- Enki toggles
local enki_wind_on = false
local enki_ghost_on = false
local enki_chaos_on = false

-- Ricer smooth hydraulic hop state
type HopState = {
    veh: string,
    elapsed: number,
}
local active_hop: HopState? = nil

-- Thread-safe command queue (drained strictly inside vise.on_tick)
type QueuedCmd = {
    cmd: string,
    msg: string?,
    weather: string?,
    pin1: string?,
    pin2: string?,
    hour: number?,
    level: number?,
    on: boolean?,
}
local cmd_queue: { QueuedCmd } = {}

-- ============================================================================
-- Utilities & Home Grid Registration
-- ============================================================================

local function noop() end

local function hud_toast(title: string, body: string)
    local msg = title .. ": " .. body
    vise.log("[FruitBowl] " .. msg)
    pcall(function()
        if type(GameUI.hud) == "table" and type(GameUI.hud.toast) == "function" then
            GameUI.hud.toast(msg)
            return
        end
        vise.native.call("VISE::_SHOW_HINT", "s->", msg)
    end)
end

local function has_native(name: string): boolean
    if not vise.native.available() then
        return false
    end
    if type(vise.native.resolve) ~= "function" then
        return true
    end
    local ok, addr = pcall(vise.native.resolve, name)
    return ok and addr ~= nil
end

local function register_base_tiles()
    if store_home_id == nil then
        local id = PhoneApp.register_home({
            id = "fruitbowl_store",
            label = "FruitBowl",
            icon_path = "fruitbowl_icons/fruitbowl_icon.png",
            on_open = noop,
        })
        if type(id) == "number" then
            store_home_id = id
            vise.log("[FruitBowl] FruitBowl tile registered (slot 12)")
            base_registered = true
        end
    else
        base_registered = true
    end
end

local function sync_pinned_tiles(pin1: string?, pin2: string?)
    if not base_registered then
        pending_pins = { pin1 = pin1, pin2 = pin2 }
        return
    end

    for _, hid in ipairs(pinned_home_ids) do
        pcall(function()
            GameUI.phone.remove("app", hid)
        end)
    end
    table.clear(pinned_home_ids)

    local list: { string } = {}
    if type(pin1) == "string" and pin1 ~= "" then
        table.insert(list, pin1)
    end
    if type(pin2) == "string" and pin2 ~= "" and pin2 ~= pin1 then
        table.insert(list, pin2)
    end

    for idx, app_id in ipairs(list) do
        local meta = PIN_META[app_id]
        if meta ~= nil then
            local hid = PhoneApp.register_home({
                id = "fruitbowl_pin_" .. app_id,
                label = meta.label,
                icon_path = meta.icon,
                on_open = noop,
            })
            if type(hid) == "number" then
                table.insert(pinned_home_ids, hid)
                vise.log("[FruitBowl] Pinned " .. meta.label .. " to Home slot " .. tostring(12 + idx))
            end
        end
    end
end

local function get_max_health(ped: string): number
    if has_native("ENTITY::GET_ENTITY_MAX_HEALTH") then
        local ok_max, max_hp = pcall(vise.native.call, "ENTITY::GET_ENTITY_MAX_HEALTH", "h->i32", ped)
        if ok_max and type(max_hp) == "number" and max_hp > 100 then
            return max_hp
        end
    end
    return 200
end

local function sync_damage_multiplier(ped: string)
    local mult = 1.0
    if matcha_one_punch_on then
        mult = 10.0
    elseif ammu_dmg_5x_on then
        mult = 5.0
    end
    ViseHelpers.set_outgoing_damage_multiplier(ped, mult)
end

-- ============================================================================
-- 2. Matcha — Wellness & God Perks
-- ============================================================================

local function do_matcha_heal(full_armor: boolean)
    local ped = ViseHelpers.player_ped()
    if ped == nil then
        hud_toast("Matcha", "Player ped unavailable")
        return
    end
    ViseHelpers.set_entity_health(ped, get_max_health(ped))
    if full_armor then
        ViseHelpers.set_ped_armour_all_zones(ped, 100.0)
        hud_toast("Matcha", "100% Health + 6-Zone Armor restored!")
    else
        hud_toast("Matcha", "100% Health restored!")
    end
end

local function apply_clear_wanted(ped: string)
    ViseHelpers.set_wanted_level(ped, 0)
    ViseHelpers.clear_wanted_level(ped)
    ViseHelpers.set_wanted_level(ped, 0)
end

local function do_matcha_clear_wanted()
    local ped = ViseHelpers.player_ped()
    if ped == nil then
        hud_toast("Matcha", "Player ped unavailable")
        return
    end
    apply_clear_wanted(ped)
    wanted_clear_timer = WANTED_CLEAR_DURATION
    hud_toast("Matcha", "Wanted level cleared!")
end

local function do_matcha_six_star()
    local ped = ViseHelpers.player_ped()
    if ped == nil then
        return
    end
    wanted_clear_timer = 0.0
    ViseHelpers.set_wanted_level(ped, 6)
    hud_toast("Matcha", "6-Star Leonida Heat activated!")
end

local function do_matcha_stamina(explicit: boolean?)
    local ped = ViseHelpers.player_ped()
    if ped == nil then
        return
    end
    matcha_stamina_on = if explicit ~= nil then explicit else not matcha_stamina_on
    ViseHelpers.set_infinite_stamina(ped, matcha_stamina_on)
    hud_toast("Matcha", if matcha_stamina_on then "Infinite Stamina: ON" else "Infinite Stamina: OFF")
end

local function do_matcha_no_ragdoll(explicit: boolean?)
    local ped = ViseHelpers.player_ped()
    if ped == nil then
        return
    end
    matcha_no_ragdoll_on = if explicit ~= nil then explicit else not matcha_no_ragdoll_on
    ViseHelpers.set_no_ragdoll(ped, matcha_no_ragdoll_on)
    hud_toast("Matcha", if matcha_no_ragdoll_on then "No-Ragdoll Balance: ON" else "No-Ragdoll Balance: OFF")
end

local function do_matcha_never_drown(explicit: boolean?)
    local ped = ViseHelpers.player_ped()
    if ped == nil then
        return
    end
    matcha_never_drown_on = if explicit ~= nil then explicit else not matcha_never_drown_on
    ViseHelpers.set_never_drown(ped, matcha_never_drown_on)
    hud_toast("Matcha", if matcha_never_drown_on then "Never Drown: ON" else "Never Drown: OFF")
end

local function do_matcha_one_punch(explicit: boolean?)
    local ped = ViseHelpers.player_ped()
    if ped == nil then
        return
    end
    matcha_one_punch_on = if explicit ~= nil then explicit else not matcha_one_punch_on
    if matcha_one_punch_on then
        ammu_dmg_5x_on = false
    end
    sync_damage_multiplier(ped)
    hud_toast("Matcha", if matcha_one_punch_on then "One-Punch 10x Damage: ON" else "One-Punch Damage: OFF")
end

-- ============================================================================
-- 3. Ammu-Nation — Weapons, Ammo & Combat Perks
-- ============================================================================

local function do_ammu_loadout()
    local ped = ViseHelpers.player_ped()
    if ped == nil then
        return
    end
    local ok = pcall(
        vise.native.call,
        "WEAPON::_GIVE_WEAPON_COLLECTION_TO_PED",
        "h,u32,u32->",
        ped,
        WEAPON_LOADOUT_POLICE,
        WEAPON_LOADOUT_REASON
    )
    hud_toast("Ammu-Nation", if ok then "Tactical Loadout equipped!" else "Loadout request sent")
end

local function do_ammu_inf_ammo(explicit: boolean?)
    local ped = ViseHelpers.player_ped()
    if ped == nil then
        return
    end
    inf_ammo_on = if explicit ~= nil then explicit else not inf_ammo_on
    ViseHelpers.set_infinite_ammo_all(ped, inf_ammo_on)
    ViseHelpers.set_infinite_ammo_clip(ped, inf_ammo_on)
    hud_toast("Ammu-Nation", if inf_ammo_on then "Infinite Ammo: ON" else "Infinite Ammo: OFF")
end

local function do_ammu_exp_ammo(explicit: boolean?)
    exp_ammo_on = if explicit ~= nil then explicit else not exp_ammo_on
    ViseHelpers.set_explosive_ammo_cheat(exp_ammo_on)
    hud_toast("Ammu-Nation", if exp_ammo_on then "Explosive Ammo: ON" else "Explosive Ammo: OFF")
end

local function do_ammu_fire_ammo(explicit: boolean?)
    fire_ammo_on = if explicit ~= nil then explicit else not fire_ammo_on
    ViseHelpers.set_fire_ammo_cheat(fire_ammo_on)
    hud_toast("Ammu-Nation", if fire_ammo_on then "Fire Ammo: ON" else "Fire Ammo: OFF")
end

local function do_ammu_carry()
    local ped = ViseHelpers.player_ped()
    if ped == nil then
        return
    end
    local inv = ViseHelpers.get_inventory_id_from_ped(ped)
    if inv ~= nil then
        ViseHelpers.set_longarm_carry_limit(inv, 10)
        hud_toast("Ammu-Nation", "Longarm carry limit set to 10!")
    else
        hud_toast("Ammu-Nation", "Inventory unavailable")
    end
end

local function do_ammu_dmg_5x(explicit: boolean?)
    local ped = ViseHelpers.player_ped()
    if ped == nil then
        return
    end
    ammu_dmg_5x_on = if explicit ~= nil then explicit else not ammu_dmg_5x_on
    if ammu_dmg_5x_on then
        matcha_one_punch_on = false
    end
    sync_damage_multiplier(ped)
    hud_toast("Ammu-Nation", if ammu_dmg_5x_on then "5x Outgoing Damage: ON" else "5x Outgoing Damage: OFF")
end

local function do_ammu_no_crits(explicit: boolean?)
    local ped = ViseHelpers.player_ped()
    if ped == nil then
        return
    end
    ammu_no_crits_on = if explicit ~= nil then explicit else not ammu_no_crits_on
    ViseHelpers.set_no_critical_hits(ped, ammu_no_crits_on)
    hud_toast("Ammu-Nation", if ammu_no_crits_on then "Headshot/Crit Immunity: ON" else "Crit Immunity: OFF")
end

-- ============================================================================
-- 4. Enki — Leonida World, Weather & Disasters
-- ============================================================================

local function do_enki_weather(weather: string)
    if weather == "" then
        ViseHelpers.set_weather(nil)
        hud_toast("Enki", "Restored dynamic Leonida weather")
    else
        local ok = ViseHelpers.set_weather(weather, 1.5)
        hud_toast("Enki", if ok then ("Weather -> " .. weather) else ("Failed: " .. weather))
    end
end

local function do_enki_clock(hour: number)
    local h = math.floor(hour) % 24
    local ok = ViseHelpers.set_clock(h, 0)
    hud_toast("Enki", if ok then string.format("Clock set to %02d:00", h) else "Clock update failed")
end

local function do_enki_flood(level: number)
    ViseHelpers.set_global_water_height_offset(level)
    ViseHelpers.override_ocean_beaufort_scale(if level > 0 then 12.0 else -1.0, level > 0)
    ViseHelpers.set_puddle_level_override(if level > 0 then 1.0 else -1.0)
    if level <= 0 then
        hud_toast("Enki", "Flood drained — normal Leonida sea level restored")
    else
        hud_toast("Enki", string.format("Storm Surge +%dm + Hurricane Beaufort 12!", math.floor(level)))
    end
end

local function do_enki_wind(explicit: boolean?)
    enki_wind_on = if explicit ~= nil then explicit else not enki_wind_on
    ViseHelpers.set_wind_speed(if enki_wind_on then 25.0 else 0.0)
    hud_toast("Enki", if enki_wind_on then "Hurricane Wind (25 m/s): ON" else "Hurricane Wind: OFF")
end

local function do_enki_ghost(explicit: boolean?)
    enki_ghost_on = if explicit ~= nil then explicit else not enki_ghost_on
    if enki_ghost_on then
        enki_chaos_on = false
        ViseHelpers.set_vehicle_density_cap(0.0)
        hud_toast("Enki", "Ghost Town Mode (0x traffic & peds): ON")
    else
        ViseHelpers.set_vehicle_density_cap(1.0)
        hud_toast("Enki", "Ghost Town Mode: OFF")
    end
end

local function do_enki_chaos(explicit: boolean?)
    enki_chaos_on = if explicit ~= nil then explicit else not enki_chaos_on
    if enki_chaos_on then
        enki_ghost_on = false
        ViseHelpers.set_vehicle_density_cap(3.0)
        hud_toast("Enki", "3x Leonida Traffic Chaos: ON")
    else
        ViseHelpers.set_vehicle_density_cap(1.0)
        hud_toast("Enki", "3x Traffic Chaos: OFF")
    end
end

-- ============================================================================
-- 5. Ricer — Street Tuner & Smooth Hydraulics
-- ============================================================================

local function get_player_veh(): string?
    local ped = ViseHelpers.player_ped()
    if ped == nil then
        hud_toast("Ricer", "Player ped unavailable")
        return nil
    end
    local veh = ViseHelpers.current_vehicle(ped)
    if veh == nil then
        hud_toast("Ricer", "Get inside a vehicle first!")
        return nil
    end
    return veh
end

local function do_ricer_repair()
    local veh = get_player_veh()
    if veh == nil then
        return
    end
    ViseHelpers.repair_vehicle(veh)
    ViseHelpers.set_vehicle_dirt_level(veh, 0.0)
    hud_toast("Ricer", "Whip repaired & detailed!")
end

local function do_ricer_flip()
    local veh = get_player_veh()
    if veh == nil then
        return
    end
    ViseHelpers.set_vehicle_on_ground_properly(veh)
    hud_toast("Ricer", "Flipped upright on all 4 wheels!")
end

local function do_ricer_jump()
    local veh = get_player_veh()
    if veh == nil then
        return
    end
    active_hop = {
        veh = veh,
        elapsed = 0.0,
    }
    hud_toast("Ricer", "Hydraulic hop!")
end

local function tick_ricer_hop(dt: number)
    local hop = active_hop
    if hop == nil then
        return
    end
    if not ViseHelpers.entity_exists(hop.veh) then
        active_hop = nil
        return
    end

    local step_dt = ViseHelpers.safe_dt(dt, 0.05)
    hop.elapsed += step_dt
    if hop.elapsed >= HOP_DURATION then
        active_hop = nil
        return
    end

    local ok_c, cx, cy, cz = ViseHelpers.entity_coords(hop.veh, false)
    if not ok_c then
        active_hop = nil
        return
    end

    local ok_v, vx, vy, _vz = ViseHelpers.entity_velocity(hop.veh, -1)
    local dx = if ok_v then vx * step_dt else 0.0
    local dy = if ok_v then vy * step_dt else 0.0

    -- Parabolic ease-out upward velocity curve: vz = v0 - g * t
    local vz = math.max(0.0, HOP_V0 - HOP_G * hop.elapsed)
    local dz = vz * step_dt

    pcall(
        vise.native.call,
        "ENTITY::SET_ENTITY_COORDS_NO_OFFSET",
        "h,v3,b,b,b,f32->",
        hop.veh,
        cx + dx,
        cy + dy,
        cz + dz,
        false,
        false,
        false,
        0.0
    )
end

local function do_ricer_nitrous()
    local veh = get_player_veh()
    if veh == nil then
        return
    end
    ViseHelpers.override_nitrous_capacity(veh, 10.0)
    ViseHelpers.set_nitrous_level(veh, 1.0)
    hud_toast("Ricer", "10x Nitrous tank topped off!")
end

local function do_ricer_boost()
    local veh = get_player_veh()
    if veh == nil then
        return
    end
    ViseHelpers.set_vehicle_forward_speed(veh, 67.0)
    hud_toast("Ricer", "150 MPH Rocket Boost!")
end

local function do_ricer_fuel()
    local veh = get_player_veh()
    if veh == nil then
        return
    end
    ViseHelpers.set_petrol_level_fraction(veh, 1.0)
    hud_toast("Ricer", "Fuel tank topped off (100%)!")
end

-- ============================================================================
-- Command Dispatcher (invoked strictly inside vise.on_tick)
-- ============================================================================

local function dispatch_command(q: QueuedCmd)
    local cmd = q.cmd
    if cmd == "toast" and type(q.msg) == "string" then
        hud_toast("FruitBowl", q.msg)
    elseif cmd == "sync_pins" then
        sync_pinned_tiles(q.pin1, q.pin2)

    -- Matcha
    elseif cmd == "matcha_heal" then
        do_matcha_heal(false)
    elseif cmd == "matcha_full" then
        do_matcha_heal(true)
    elseif cmd == "matcha_clear_wanted" then
        do_matcha_clear_wanted()
    elseif cmd == "matcha_six_star" then
        do_matcha_six_star()
    elseif cmd == "matcha_stamina" then
        do_matcha_stamina(q.on)
    elseif cmd == "matcha_no_ragdoll" then
        do_matcha_no_ragdoll(q.on)
    elseif cmd == "matcha_never_drown" then
        do_matcha_never_drown(q.on)
    elseif cmd == "matcha_one_punch" then
        do_matcha_one_punch(q.on)

    -- Ammu-Nation
    elseif cmd == "ammu_loadout" then
        do_ammu_loadout()
    elseif cmd == "ammu_inf_ammo" then
        do_ammu_inf_ammo(q.on)
    elseif cmd == "ammu_exp_ammo" then
        do_ammu_exp_ammo(q.on)
    elseif cmd == "ammu_fire_ammo" then
        do_ammu_fire_ammo(q.on)
    elseif cmd == "ammu_carry" then
        do_ammu_carry()
    elseif cmd == "ammu_dmg_5x" then
        do_ammu_dmg_5x(q.on)
    elseif cmd == "ammu_no_crits" then
        do_ammu_no_crits(q.on)

    -- Enki
    elseif cmd == "enki_weather" and type(q.weather) == "string" then
        do_enki_weather(q.weather)
    elseif cmd == "enki_clock" and type(q.hour) == "number" then
        do_enki_clock(q.hour)
    elseif cmd == "enki_flood" and type(q.level) == "number" then
        do_enki_flood(q.level)
    elseif cmd == "enki_wind" then
        do_enki_wind(q.on)
    elseif cmd == "enki_ghost" then
        do_enki_ghost(q.on)
    elseif cmd == "enki_chaos" then
        do_enki_chaos(q.on)

    -- Ricer
    elseif cmd == "ricer_repair" then
        do_ricer_repair()
    elseif cmd == "ricer_flip" then
        do_ricer_flip()
    elseif cmd == "ricer_jump" then
        do_ricer_jump()
    elseif cmd == "ricer_nitrous" then
        do_ricer_nitrous()
    elseif cmd == "ricer_boost" then
        do_ricer_boost()
    elseif cmd == "ricer_fuel" then
        do_ricer_fuel()
    end
end

-- ============================================================================
-- Real-time VISE Event Bus Handler (`ifruit-companion.asi` -> `fruitbowl.luau`)
-- ============================================================================

local function parse_json_str(raw: string, key: string): string?
    return string.match(raw, '"' .. key .. '"%s*:%s*"([^"]*)"')
end

local function parse_json_num(raw: string, key: string): number?
    local s = string.match(raw, '"' .. key .. '"%s*:%s*([%-]?%d+%.?%d*)')
    if s ~= nil then
        return tonumber(s)
    end
    return nil
end

if type(vise.events) == "table" and type(vise.events.on) == "function" then
    vise.events.on("fruitbowl:cmd", function(payload: any)
        local cmd: string? = nil
        local msg: string? = nil
        local weather: string? = nil
        local pin1: string? = nil
        local pin2: string? = nil
        local hour: number? = nil
        local level: number? = nil
        local on_val: boolean? = nil

        if type(payload) == "table" then
            if type(payload.cmd) == "string" then cmd = payload.cmd end
            if type(payload.msg) == "string" then msg = payload.msg end
            if type(payload.weather) == "string" then weather = payload.weather end
            if type(payload.pin1) == "string" then pin1 = payload.pin1 end
            if type(payload.pin2) == "string" then pin2 = payload.pin2 end
            if type(payload.hour) == "number" then hour = payload.hour end
            if type(payload.level) == "number" then level = payload.level end
            if type(payload.on) == "boolean" then on_val = payload.on end
        elseif type(payload) == "string" then
            cmd = parse_json_str(payload, "cmd")
            msg = parse_json_str(payload, "msg")
            weather = parse_json_str(payload, "weather")
            pin1 = parse_json_str(payload, "pin1")
            pin2 = parse_json_str(payload, "pin2")
            hour = parse_json_num(payload, "hour")
            level = parse_json_num(payload, "level")
            if string.find(payload, '"on"%s*:%s*true') ~= nil then
                on_val = true
            elseif string.find(payload, '"on"%s*:%s*false') ~= nil then
                on_val = false
            end
        end

        if cmd ~= nil and cmd ~= "" then
            table.insert(cmd_queue, {
                cmd = cmd,
                msg = msg,
                weather = weather,
                pin1 = pin1,
                pin2 = pin2,
                hour = hour,
                level = level,
                on = on_val,
            })
        end
    end)
end

-- ============================================================================
-- Main Tick & Unload Lifecycle
-- ============================================================================

vise.on_tick(function(dt: number)
    local step_dt = ViseHelpers.safe_dt(dt, 0.1)

    GameUI.update()
    if type(vise.gameui) == "table" and vise.gameui.available() then
        if not base_registered then
            retry_timer -= step_dt
            if retry_timer <= 0.0 then
                retry_timer = 3.0
                register_base_tiles()
                if base_registered and pending_pins ~= nil then
                    local pins = pending_pins
                    pending_pins = nil
                    sync_pinned_tiles(pins.pin1, pins.pin2)
                end
            end
        end
    end

    -- Drain queued fruitbowl:cmd events strictly on the script tick thread
    if #cmd_queue > 0 then
        local batch = cmd_queue
        cmd_queue = {}
        for _, q in ipairs(batch) do
            dispatch_command(q)
        end
    end

    if not vise.native.available() then
        return
    end

    -- Matcha short wanted-clear suppression window (prevents nearby cops immediately re-starring)
    if wanted_clear_timer > 0.0 then
        wanted_clear_timer -= step_dt
        local ped = ViseHelpers.player_ped()
        if ped ~= nil then
            apply_clear_wanted(ped)
        end
        if wanted_clear_timer <= 0.0 then
            wanted_clear_timer = 0.0
        end
    end

    -- Enki per-frame population overrides
    if enki_ghost_on then
        ViseHelpers.apply_ghost_town_this_frame()
    elseif enki_chaos_on then
        ViseHelpers.apply_chaos_traffic_this_frame(3.0)
    end

    -- Ricer smooth multi-frame hydraulic hop
    if active_hop ~= nil then
        tick_ricer_hop(step_dt)
    end
end)

vise.on_unload(function()
    active_hop = nil
    wanted_clear_timer = 0.0

    for _, hid in ipairs(pinned_home_ids) do
        pcall(function()
            GameUI.phone.remove("app", hid)
        end)
    end
    table.clear(pinned_home_ids)

    if store_home_id ~= nil then
        pcall(function()
            GameUI.phone.remove("app", store_home_id)
        end)
        store_home_id = nil
    end

    ViseHelpers.cleanup()
end)
