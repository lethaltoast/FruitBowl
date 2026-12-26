--!strict
-- FruitBowl 1.3.0 | VISE 0.9.10 | GTA VI 1.0.2.1
-- Play is a standalone in-game phone app. No network or companion required.
local Play = require("fruitbowl_play")
local GameUI = require("game_ui")
local PhoneApp = require("phone_app")
local ViseHelpers = require("vise_helpers")

-- Verified GTA VI 1.0.2.1 Throwables & Special Guns (from Kerosene 0.14 weapons.txt)
local KEROSENE_EXTRA_WEAPONS: { [string]: number } = {
    flash_grenade = 0x82ACE2D4,
    frag_grenade = 0xC24E18BF,
    molotov = 0x517AB3F0,
    sticky_bomb = 0x25EAE03C,
    arras_bullhead = 0x9C7767FE,
    arras_flasher = 0xCECD88AB,
    coil_shocker = 0xF591E1D5,
}

local function fb_give_weapon_hash(hash_u32: number, ammo: number): boolean
    if not vise.native.available() then
        return false
    end
    local ped = ViseHelpers.player_ped()
    if ped == nil then
        return false
    end
    -- VISE owns the async inventory task token on this game build.
    local ok, accepted = pcall(vise.native.call, "VISE::_GIVE_ITEM_TO_PED", "h,u32,i32->i32", ped, hash_u32, ammo)
    return ok and accepted == 1
end

local WANTED_CLEAR_DURATION = 1.5

-- ============================================================================
-- Runtime State
-- ============================================================================

local store_home_id: number? = nil
local base_registered = false
local retry_timer = 0.0
local tile_attempts = 0
local effect_owner: string? = nil

-- Matcha toggles & wanted-clear suppression window
local matcha_stamina_on = false
local matcha_no_ragdoll_on = false
local matcha_never_drown_on = false
local matcha_one_punch_on = false
local matcha_god_mode_on = false
local wanted_clear_timer = 0.0
local ricer_no_trackers_on = false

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

-- FLEECA verified 1.0.2.1 currency buckets (VISE::_ADD_CASH)
local FLEECA_WALLET_BUCKET = 0x96F2DE61
local FLEECA_BANK_BUCKET = 0x545AA73A
local FLEECA_STASH_BUCKET = 0xA1768710
local FLEECA_WALLET_MAX = 1000000

-- Ricer non-blocking vehicle spawn state
type PendingVehSpawn = {
    model: string,
    hash64: string,
    owner: string,
    elapsed: number,
}
local pending_veh: PendingVehSpawn? = nil

-- Catfish non-blocking ped/animal spawn + nearby selector + clothing control
type PendingPedSpawn = {
    model: string,
    hash64: string,
    elapsed: number,
    queued: boolean,
    sx: number,
    sy: number,
    sz: number,
}
type NearbyEntry = {
    handle: string,
    label: string,
    dist: number,
}
local pending_ped: PendingPedSpawn? = nil
local catfish_spawned: { { handle: string, model: string } } = {}
local catfish_nearby: { NearbyEntry } = {}
local catfish_selected_idx: number = 1
local catfish_keep_undressed_peds: { [string]: boolean } = {}
local catfish_keep_timer: number = 0.0
local CATFISH_ALL_SLOTS: { string } = {
    "hats", "eyewear", "masks", "shirts_full", "coats", "pants", "boots", "accessories", "jewelry",
}

-- Thread-safe command queue (drained strictly inside vise.on_tick)
type QueuedCmd = {
    cmd: string,
    msg: string?,
    weather: string?,
    hour: number?,
    level: number?,
    on: boolean?,
    model: string?,
    bucket: string?,
    amount: number?,
    slot: string?,
    idx: number?,
    filter: number?,
    radius: number?,
    ui_scale: number?,
}
local cmd_queue: { QueuedCmd } = {}

-- ============================================================================
-- Utilities & Home Grid Registration
-- ============================================================================

local function in_range(v: any, low: number, high: number): boolean
    return type(v) == "number" and v >= low and v <= high
end

local function home_tile_open(id: number)
    -- The legacy tile has no in-script overlay. End the launch hold so the
    -- player can immediately turn the home page again.
    if vise.gameui and vise.gameui.phone and vise.gameui.phone.overlay_set then
        pcall(vise.gameui.phone.overlay_set, id, false)
    end
end

local function hud_toast(title: string, body: string)
    local msg = title .. ": " .. body
    vise.log("[FruitBowl] " .. msg)
    local ok, id = pcall(GameUI.notice, "toast", title, body)
    if not ok or not id then pcall(GameUI.hint, title, body, 2.5) end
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
        -- A standalone Play install intentionally omits the old home tile icon.
        -- VISE returns nil for a missing PNG. Bound retries after GameUI is ready.
        tile_attempts += 1
        local id = PhoneApp.register_home({
            id = "fruitbowl_store",
            label = "FruitBowl",
            icon_path = "fruitbowl_icons/fruitbowl_icon.png",
            on_open = home_tile_open,
        })
        if type(id) == "number" then
            store_home_id = id
            vise.log("[FruitBowl] FruitBowl tile registered (slot 12)")
            base_registered = true
        elseif tile_attempts >= 3 then
            base_registered = true
        end
    else
        base_registered = true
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
    if not ViseHelpers.set_entity_health(ped, get_max_health(ped)) then
        hud_toast("Matcha", "Health unavailable")
        return
    end
    if full_armor then
        local applied = ViseHelpers.set_ped_armour_all_zones(ped, 100.0)
        hud_toast("Matcha", if applied then "100% Health + 6-Zone Armor restored!" else "Health restored. Armor unavailable.")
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

local function do_matcha_god_mode(explicit: boolean?)
    local ped = ViseHelpers.player_ped()
    if ped == nil then
        return
    end
    matcha_god_mode_on = if explicit ~= nil then explicit else not matcha_god_mode_on
    if has_native("ENTITY::SET_ENTITY_INVINCIBLE") then
        pcall(vise.native.call, "ENTITY::SET_ENTITY_INVINCIBLE", "h,b->", ped, matcha_god_mode_on)
    end
    hud_toast("Matcha", if matcha_god_mode_on then "God Mode: ON" else "God Mode: OFF")
end

-- ============================================================================
-- 3. Ammu-Nation — Weapon & Ammo Mods
-- ============================================================================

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

local ENKI_WEATHER_MAP: { [string]: number } = {
    EXTRASUNNY = ViseHelpers.WEATHER_HASHES.SUN,
    CLEAR = ViseHelpers.WEATHER_HASHES.SUN,
    SUN = ViseHelpers.WEATHER_HASHES.SUN,
    CLOUDS = ViseHelpers.WEATHER_HASHES.WIND,
    WIND = ViseHelpers.WEATHER_HASHES.WIND,
    OVERCAST = ViseHelpers.WEATHER_HASHES.FOG,
    FOGGY = ViseHelpers.WEATHER_HASHES.FOG,
    FOG = ViseHelpers.WEATHER_HASHES.FOG,
    RAIN = ViseHelpers.WEATHER_HASHES.RAIN,
    THUNDER = ViseHelpers.WEATHER_HASHES.THUNDER,
    BLIZZARD = ViseHelpers.WEATHER_HASHES.SNOW,
    SNOW = ViseHelpers.WEATHER_HASHES.SNOW,
    HAIL = ViseHelpers.WEATHER_HASHES.HAIL,
}

local function do_enki_weather(weather: string)
    if weather == "" then
        local ok = ViseHelpers.set_weather(nil)
        hud_toast("Enki", if ok then "Restored dynamic Leonida weather" else "Weather unavailable")
    else
        local key = string.upper(weather)
        local hash = ENKI_WEATHER_MAP[key]
        local ok = false
        if hash ~= nil then
            ok = ViseHelpers.set_curr_weather_state(hash, hash, 1.0, true)
        end
        if not ok then
            ok = ViseHelpers.set_weather(weather, 1.0)
        end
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
    local fixed = ViseHelpers.repair_vehicle(veh)
    local washed = ViseHelpers.set_vehicle_dirt_level(veh, 0.0)
    hud_toast("Ricer", if fixed and washed then "Whip repaired & detailed!" elseif fixed then "Repaired" else "Repair unavailable")
end

local function do_ricer_flip()
    local veh = get_player_veh()
    if veh == nil then
        return
    end
    local placed = ViseHelpers.set_vehicle_on_ground_properly(veh)
    hud_toast("Ricer", if placed then "Flipped upright" else "No safe ground found")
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
    hud_toast("Ricer", "Jump!")
end

local function tick_ricer_hop(dt: number)
    local hop = active_hop
    if hop == nil then
        return
    end
    local ped = ViseHelpers.player_ped()
    if not ped or ViseHelpers.current_vehicle(ped) ~= hop.veh then
        active_hop = nil
        return
    end

    local step_dt = ViseHelpers.safe_dt(dt, 0.05)
    hop.elapsed += step_dt
    if hop.elapsed >= 0.14 then
        active_hop = nil
        return
    end

    -- Preserve 100% of current forward/backward/sideways velocity while applying upward jump impulse
    local ok_v, vx, vy, vz = ViseHelpers.entity_velocity(hop.veh, -1)
    if not ok_v then
        active_hop = nil
        return
    end
    local jump_vz = math.max(vz, 9.8)
    pcall(vise.native.call, "ENTITY::SET_ENTITY_VELOCITY", "h,v3->", hop.veh, vx, vy, jump_vz)
end

local function apply_no_trackers_to_veh(veh: string)
    if has_native("VEHICLE::SET_VEHICLE_IS_STOLEN") then
        pcall(vise.native.call, "VEHICLE::SET_VEHICLE_IS_STOLEN", "h,b->", veh, false)
    end
    if has_native("VEHICLE::SET_VEHICLE_ALARM") then
        pcall(vise.native.call, "VEHICLE::SET_VEHICLE_ALARM", "h,b->", veh, false)
    end
end

local function do_ricer_no_trackers(explicit: boolean?)
    ricer_no_trackers_on = if explicit ~= nil then explicit else not ricer_no_trackers_on
    if ricer_no_trackers_on then
        local ped = ViseHelpers.player_ped()
        if ped ~= nil then
            apply_clear_wanted(ped)
            local veh = ViseHelpers.current_vehicle(ped)
            if veh ~= nil then
                apply_no_trackers_to_veh(veh)
            end
        end
    end
    if type(vise.storage) == "table" and type(vise.storage.set) == "function" then
        pcall(vise.storage.set, "ricer_no_trackers", if ricer_no_trackers_on then 1 else 0)
    end
    hud_toast("Ricer", if ricer_no_trackers_on then "Disable Trackers / Theft: ON" else "Disable Trackers / Theft: OFF")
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
    local filled = ViseHelpers.set_petrol_level_fraction(veh, 1.0)
    hud_toast("Ricer", if filled then "Fuel tank full" else "Fuel unavailable")
end

local function release_model(hash: string)
    pcall(vise.native.call, "STREAMING::SET_MODEL_AS_NO_LONGER_NEEDED", "u64->", hash)
end

local function delivery_player(): string?
    local ped = ViseHelpers.player_ped()
    if not ped or ViseHelpers.is_player_switch_in_progress() then
        return nil
    end
    local ok, dead = pcall(vise.native.call, "ENTITY::IS_ENTITY_DEAD", "h->b", ped)
    return if ok and dead == false then ped else nil
end

local function spawn_ricer_veh_now(model_name: string, hash64: string, ped: string)
    local ok_pos, px, py, pz = ViseHelpers.entity_coords(ped, true)
    if not ok_pos or not in_range(px, -32767, 32767) or not in_range(py, -32767, 32767)
        or not in_range(pz, -2699, 2699) or px * px + py * py < 1 then
        hud_toast("Ricer", "Position unavailable")
        return
    end
    local ok_h, heading = ViseHelpers.entity_heading(ped)
    if not ok_h or not in_range(heading, -1e9, 1e9) then
        hud_toast("Ricer", "Heading unavailable")
        return
    end
    local h_rad = heading
    local sx = px - math.sin(h_rad) * 5.8
    local sy = py + math.cos(h_rad) * 5.8
    local sz = pz + 0.45

    local ok_c, acc = pcall(
        vise.native.call,
        "VISE::_CREATE_VEHICLE",
        "u64,v3,f32->i32",
        hash64,
        sx,
        sy,
        sz,
        h_rad
    )
    if ok_c and acc == 1 then
        if ricer_no_trackers_on then
            apply_clear_wanted(ped)
            wanted_clear_timer = 2.0
        end
        hud_toast("Ricer", "Delivery accepted: " .. model_name)
    else
        hud_toast("Ricer", "Spawn rejected for " .. model_name)
    end
end

local function queue_vehicle(model_name: string, hash64: string): boolean
    if pending_veh ~= nil then
        hud_toast("Ricer","Vehicle already loading")
        return false
    end
    if not has_native("VISE::_CREATE_VEHICLE") then
        hud_toast("Ricer", "VISE vehicle support unavailable")
        return false
    end
    local owner = delivery_player()
    if not owner then
        hud_toast("Ricer", "Player unavailable")
        return false
    end
    local ok,valid = pcall(vise.native.call,"STREAMING::IS_MODEL_A_VEHICLE","u64->b",hash64)
    if not ok or not valid then
        hud_toast("Ricer","Invalid vehicle model")
        return false
    end
    if not pcall(vise.native.call, "STREAMING::REQUEST_MODEL", "u64->", hash64) then
        hud_toast("Ricer", "Model streaming unavailable")
        return false
    end
    -- Garage can call us directly, bypassing the queued command dispatcher.
    effect_owner = owner
    pending_veh = { model = model_name, hash64 = hash64, owner = owner, elapsed = 0.0 }
    return true
end

local function do_ricer_spawn_veh(model_name: string)
    queue_vehicle(model_name, ViseHelpers.model_hash64(model_name))
end

local function tick_ricer_veh_spawn(dt: number)
    local pv = pending_veh
    if pv == nil then
        return
    end
    -- A respawn can retain the same ped handle. Observe death during loading,
    -- before a subsequent model-ready tick can spawn at a different location.
    if delivery_player() ~= pv.owner then
        pending_veh = nil
        release_model(pv.hash64)
        hud_toast("Ricer", "Delivery cancelled")
        return
    end
    pv.elapsed += dt
    local ok, loaded = pcall(vise.native.call, "STREAMING::HAS_MODEL_LOADED", "u64->b", pv.hash64)
    if ok and not loaded and pv.elapsed < 2.5 then return end
    pending_veh = nil
    if ok and loaded then
        spawn_ricer_veh_now(pv.model, pv.hash64, pv.owner)
    else
        hud_toast("Ricer", "Model unavailable: " .. pv.model)
    end
    release_model(pv.hash64)
end

-- ============================================================================
-- 6. FLEECA — Wallet, BuckMe bank and stash
-- ============================================================================

local function fleeca_query_bucket(bucket_hash: number): number?
    if not has_native("VISE::_ADD_CASH") then
        return nil
    end
    local ok, bal = pcall(vise.native.call, "VISE::_ADD_CASH", "u32,i64->i64", bucket_hash, 0)
    if ok and in_range(bal,0,999999999) then
        return bal
    end
    return nil
end

local function fleeca_save_balances(w: number?, b: number?, s: number?)
    if type(vise.storage) ~= "table" or type(vise.storage.set) ~= "function" then
        return
    end
    if w ~= nil then pcall(vise.storage.set, "fleeca_wallet", math.floor(w)) end
    if b ~= nil then pcall(vise.storage.set, "fleeca_bank", math.floor(b)) end
    if s ~= nil then pcall(vise.storage.set, "fleeca_stash", math.floor(s)) end
end

local function do_fleeca_sync()
    local w = fleeca_query_bucket(FLEECA_WALLET_BUCKET)
    local b = fleeca_query_bucket(FLEECA_BANK_BUCKET)
    local s = fleeca_query_bucket(FLEECA_STASH_BUCKET)
    fleeca_save_balances(w, b, s)
end

-- A direct write to BuckMe can put the inventory and the game's books out of
-- sync until reload. Only the wallet and stash use nonzero _ADD_CASH calls.
local function transact(bucket: number, requested: number): (number, number?)
    if bucket ~= FLEECA_WALLET_BUCKET and bucket ~= FLEECA_STASH_BUCKET then
        return 0, nil
    end
    if not in_range(requested, -999999999, 999999999) or requested % 1 ~= 0 then
        return 0, nil
    end
    local current = fleeca_query_bucket(bucket)
    if current == nil then
        return 0, nil
    end
    local limit = if bucket == FLEECA_WALLET_BUCKET then FLEECA_WALLET_MAX else 999999999
    local delta = math.clamp(requested, -current, math.max(0, limit - current))
    if delta == 0 then
        return 0, current
    end
    local ok, after = pcall(vise.native.call, "VISE::_ADD_CASH", "u32,i64->i64", bucket, delta)
    if not ok or not in_range(after, 0, 999999999) then
        return 0, nil
    end
    if after ~= current + delta then
        return 0, nil
    end
    do_fleeca_sync()
    return delta, after
end

-- Native BuckMe transactions return the amount booked. The balance may
-- still be stale this frame. Check it on later ticks without reissuing the write.
type BankReceipt = { expected: number, elapsed: number, nextRead: number }
local pendingBank: BankReceipt? = nil

local function refresh_bank(dt: number)
    local receipt = pendingBank
    if not receipt then
        return
    end
    receipt.elapsed += dt
    if receipt.elapsed < receipt.nextRead then
        return
    end
    receipt.nextRead = receipt.elapsed + 0.2
    local current = fleeca_query_bucket(FLEECA_BANK_BUCKET)
    if current == receipt.expected then
        fleeca_save_balances(nil, current, nil)
        pendingBank = nil
    elseif receipt.elapsed >= 2 then
        -- Keep only the balance actually observed, even if another booking
        -- made it impossible to confirm this particular transaction.
        fleeca_save_balances(nil, current, nil)
        pendingBank = nil
        hud_toast("Fleeca", "Bank balance unconfirmed. Refresh before retrying.")
    end
end

local function book_bank(name: string, requested: number)
    if pendingBank then
        hud_toast("Fleeca", "Waiting for the previous bank transaction")
        return
    end
    local before = fleeca_query_bucket(FLEECA_BANK_BUCKET)
    if not before then
        hud_toast("Fleeca", "Bank unavailable")
        return
    end
    local credit = requested > 0
    local amount = if credit then requested else math.min(before, -requested)
    if amount == 0 then
        hud_toast("Fleeca", "No change. Check the balance or cap.")
        return
    end
    local book = if credit then ViseHelpers.credit_bank_account else ViseHelpers.debit_bank_account
    local ok, booked = book(amount)
    if not ok or not in_range(booked, 0, amount) or (not credit and booked ~= 0 and booked ~= amount) then
        hud_toast("Fleeca", "Bank transaction unavailable")
        return
    end
    if booked == 0 then
        hud_toast("Fleeca", "No change. Check the balance or cap.")
        return
    end
    pendingBank = { expected = before + (if credit then booked else -booked), elapsed = 0, nextRead = 0.1 }
    hud_toast("Fleeca", string.format("%s %s$%d accepted", name, if credit then "+" else "-", booked))
end

local function do_fleeca_delta(bucket_name: string, raw_amount: number)
    if bucket_name == "bank" or bucket_name == "buckme" then
        book_bank(bucket_name, raw_amount)
        return
    end
    local bucket = if bucket_name == "stash"
        then FLEECA_STASH_BUCKET
        elseif bucket_name == "wallet" or bucket_name == "cash" then FLEECA_WALLET_BUCKET
        else nil
    if not bucket then
        hud_toast("Fleeca", "Unknown account")
        return
    end
    local actual, after = transact(bucket, raw_amount)
    if not after then
        hud_toast("Fleeca", "Transaction unavailable")
        return
    end
    if actual == 0 then
        hud_toast("Fleeca", "No change. Check the balance or cap.")
        return
    end
    hud_toast("Fleeca", string.format("%s %s$%d (Bal: $%d)", bucket_name,
        if actual > 0 then "+" else "-", math.abs(actual), after))
end

-- ============================================================================
-- 7. Catfish — Ped & Animal Spawner + Safe Nearby Ped Clothing Control
-- ============================================================================

local function make_handle_buf(handle: string): buffer
    local b = buffer.create(16)
    buffer.writestring(b, 0, handle, math.min(16, #handle))
    return b
end

-- _CREATE_PED returns queue acceptance only. Never claim an arbitrary bystander.
local function matching_ped(handle: string, hash: string): boolean
    local player = ViseHelpers.player_ped()
    if not player or handle == player or not ViseHelpers.entity_exists(handle) then return false end
    local ok, model = pcall(vise.native.call, "ENTITY::GET_ENTITY_MODEL", "h->u64", handle)
    return ok and type(model) == "string" and string.upper(model) == string.upper(hash)
end

local function catfish_safe_delete_ped(handle: string, model: string): boolean
    if not matching_ped(handle, ViseHelpers.model_hash64(model)) then return false end
    local ok = pcall(vise.native.call, "PED::DELETE_PED", "buf->", make_handle_buf(handle))
    if not ok then
        ok = pcall(vise.native.call, "ENTITY::DELETE_ENTITY", "buf->", make_handle_buf(handle))
    end
    return ok
end

local function catfish_publish_state()
    if type(vise.storage) ~= "table" or type(vise.storage.set) ~= "function" then
        return
    end
    -- Prune dead spawned handles
    local alive_spawned: { { handle: string, model: string } } = {}
    for _, item in ipairs(catfish_spawned) do
        if ViseHelpers.entity_exists(item.handle) then
            table.insert(alive_spawned, item)
        end
    end
    catfish_spawned = alive_spawned

    local parts: { string } = {}
    for i, entry in ipairs(catfish_nearby) do
        if i <= 6 then
            local keep = catfish_keep_undressed_peds[entry.handle] == true
            table.insert(parts, string.format("%s (%.1fm)%s", entry.label, entry.dist, if keep then " [LOCKED]" else ""))
        end
    end
    pcall(vise.storage.set, "catfish_spawned_count", #catfish_spawned)
    pcall(vise.storage.set, "catfish_selected_idx", catfish_selected_idx)
    pcall(vise.storage.set, "catfish_nearby_list", table.concat(parts, "|"))
    local sel = catfish_nearby[catfish_selected_idx]
    local sel_keep = sel ~= nil and catfish_keep_undressed_peds[sel.handle] == true
    pcall(vise.storage.set, "catfish_keep_on", if sel_keep then 1 else 0)
end

local function catfish_find_closest_ped_at(x: number, y: number, z: number, radius: number): (string?, boolean)
    local out_ped = buffer.create(16)
    local ok, found = pcall(
        vise.native.call,
        "PED::GET_CLOSEST_PED",
        "v3,f32,b,b,buf,b,b,b,b->b",
        x, y, z, radius,
        true, true, out_ped, false, false, false, false
    )
    if not ok or type(found) ~= "boolean" then return nil, false end
    if not found then return nil, true end
    local cand = buffer.readstring(out_ped, 0, 16)
    if not vise.native.handle_valid(cand) then return nil, false end
    return cand, true
end

local function do_catfish_spawn(model_name: string)
    if pending_ped ~= nil then
        hud_toast("Catfish", "Already loading a model")
        return
    end
    catfish_publish_state()
    if #catfish_spawned >= 16 then
        hud_toast("Catfish", "Despawn a model first")
        return
    end
    if not has_native("VISE::_CREATE_PED") then
        hud_toast("Catfish", "VISE ped support unavailable")
        return
    end
    if not ViseHelpers.player_ped() or ViseHelpers.is_player_switch_in_progress() then
        hud_toast("Catfish", "Player unavailable")
        return
    end
    local hash = ViseHelpers.model_hash64(model_name)
    local ok, valid = pcall(vise.native.call, "STREAMING::IS_MODEL_A_PED", "u64->b", hash)
    if not ok or not valid then
        hud_toast("Catfish", "Invalid model")
        return
    end
    if not pcall(vise.native.call, "STREAMING::REQUEST_MODEL", "u64->", hash) then
        hud_toast("Catfish", "Model streaming unavailable")
        return
    end
    pending_ped = {
        model = model_name, hash64 = hash, elapsed = 0, queued = false, sx = 0, sy = 0, sz = 0,
    }
    hud_toast("Catfish", "Loading " .. model_name .. "...")
end

local function finish_ped_request(pp: PendingPedSpawn, message: string)
    pending_ped = nil
    release_model(pp.hash64)
    hud_toast("Catfish", message)
    catfish_publish_state()
end

local function tick_catfish_ped_spawn(dt: number)
    local pp = pending_ped
    if not pp then return end
    pp.elapsed += dt
    if not pp.queued then
        local ok, loaded = pcall(vise.native.call, "STREAMING::HAS_MODEL_LOADED", "u64->b", pp.hash64)
        if ok and not loaded and pp.elapsed < 2.5 then return end
        if not ok or not loaded then return finish_ped_request(pp, "Model unavailable") end
        local ped = ViseHelpers.player_ped()
        if not ped then return finish_ped_request(pp, "Player unavailable") end
        local ok_pos, px, py, pz = ViseHelpers.entity_coords(ped, true)
        local ok_h, heading = ViseHelpers.entity_heading(ped)
        if not ok_pos or not ok_h then return finish_ped_request(pp, "Position unavailable") end
        pp.sx, pp.sy, pp.sz = px - math.sin(heading) * 3, py + math.cos(heading) * 3, pz
        local occupant, checked = catfish_find_closest_ped_at(pp.sx, pp.sy, pp.sz, 1.25)
        if occupant or not checked then return finish_ped_request(pp, "Find a clear space") end
        local accepted, result = pcall(vise.native.call, "VISE::_CREATE_PED", "u64,v3,f32->i32",
            pp.hash64, pp.sx, pp.sy, pp.sz, heading + math.pi)
        if not accepted or result ~= 1 then return finish_ped_request(pp, "Spawn rejected") end
        pp.queued = true
        pp.elapsed = 0.0
        return
    end

    local found = catfish_find_closest_ped_at(pp.sx, pp.sy, pp.sz, 0.7)
    if found and matching_ped(found, pp.hash64) then
        local ok, x, y, z = ViseHelpers.entity_coords(found, true)
        if ok and (x - pp.sx)^2 + (y - pp.sy)^2 + (z - pp.sz)^2 <= 0.49 then
            for _, item in ipairs(catfish_spawned) do
                if item.handle == found then return finish_ped_request(pp, "Already tracking that model") end
            end
            table.insert(catfish_spawned, { handle = found, model = pp.model })
            return finish_ped_request(pp, "Spawned " .. pp.model .. " (#" .. tostring(#catfish_spawned) .. ")")
        end
    end
    if pp.elapsed >= 1.5 then finish_ped_request(pp, "Spawn unconfirmed. No NPC claimed.") end
end

local function do_catfish_despawn_last()
    while #catfish_spawned > 0 do
        local last = table.remove(catfish_spawned)
        if last ~= nil then
            catfish_keep_undressed_peds[last.handle] = nil
            if catfish_safe_delete_ped(last.handle, last.model) then
                hud_toast("Catfish", "Despawned " .. last.model)
                catfish_publish_state()
                return
            end
        end
    end
    hud_toast("Catfish", "No spawned models to despawn")
    catfish_publish_state()
end

local function do_catfish_despawn_all()
    local removed = 0
    for _, item in ipairs(catfish_spawned) do
        catfish_keep_undressed_peds[item.handle] = nil
        if catfish_safe_delete_ped(item.handle, item.model) then
            removed += 1
        end
    end
    table.clear(catfish_spawned)
    hud_toast("Catfish", "Despawned " .. tostring(removed) .. " model(s)")
    catfish_publish_state()
end

local function do_catfish_scan_nearby()
    local ped = ViseHelpers.player_ped()
    if ped == nil then
        return
    end
    local ok_pos, px, py, pz = ViseHelpers.entity_coords(ped, true)
    if not ok_pos then
        return
    end

    local seen: { [string]: boolean } = {}
    local found_list: { NearbyEntry } = {}

    local function try_add(h: string, label_hint: string?)
        if seen[h] or not ViseHelpers.entity_exists(h) then
            return
        end
        seen[h] = true
        local ok_c, cx, cy, cz = ViseHelpers.entity_coords(h, true)
        local dist = 0.0
        if ok_c then
            local dx, dy, dz = cx - px, cy - py, cz - pz
            dist = math.sqrt(dx * dx + dy * dy + dz * dz)
        end
        local lbl = label_hint or ("Nearby Ped #" .. tostring(#found_list + 1))
        table.insert(found_list, { handle = h, label = lbl, dist = dist })
    end

    -- Include still-alive Catfish-spawned models first with their real names
    for _, item in ipairs(catfish_spawned) do
        try_add(item.handle, item.model)
    end

    -- Safe 16-byte buffer ring scan around player (zero raw pointer arrays)
    local probe_offsets = {
        { 0.0, 0.0, 12.0 },
        { 6.0, 0.0, 8.0 }, { -6.0, 0.0, 8.0 }, { 0.0, 6.0, 8.0 }, { 0.0, -6.0, 8.0 },
        { 12.0, 12.0, 12.0 }, { -12.0, 12.0, 12.0 }, { 12.0, -12.0, 12.0 }, { -12.0, -12.0, 12.0 },
    }
    for _, off in ipairs(probe_offsets) do
        if #found_list >= 6 then
            break
        end
        local cand = catfish_find_closest_ped_at(px + off[1], py + off[2], pz, off[3])
        if cand ~= nil then
            try_add(cand, nil)
        end
    end

    table.sort(found_list, function(a: NearbyEntry, b: NearbyEntry): boolean
        return a.dist < b.dist
    end)

    catfish_nearby = found_list
    if catfish_selected_idx > #catfish_nearby then
        catfish_selected_idx = 1
    end
    catfish_publish_state()
    hud_toast("Catfish", "Found " .. tostring(#catfish_nearby) .. " nearby model(s)")
end

local function do_catfish_select_nearby(idx: number)
    if idx >= 1 and idx <= #catfish_nearby then
        catfish_selected_idx = idx
        local entry = catfish_nearby[idx]
        hud_toast("Catfish", "Selected: " .. entry.label)
        catfish_publish_state()
    end
end

local function catfish_get_target_ped(): string?
    local entry = catfish_nearby[catfish_selected_idx]
    if entry ~= nil and ViseHelpers.entity_exists(entry.handle) then
        return entry.handle
    end
    -- Auto-scan once if none selected yet
    do_catfish_scan_nearby()
    local retry = catfish_nearby[catfish_selected_idx]
    if retry ~= nil and ViseHelpers.entity_exists(retry.handle) then
        return retry.handle
    end
    return nil
end

local function catfish_strip_tags_on_ped(target_ped: string, tags: { string }): boolean
    if not ViseHelpers.entity_exists(target_ped) then
        return false
    end
    local stripped_any = false
    -- Always safely knock off wearable props (hats/glasses) when applicable
    if has_native("PED::KNOCK_OFF_PED_PROP") then
        for _, t in ipairs(tags) do
            if t == "hats" or t == "eyewear" or t == "masks" then
                pcall(vise.native.call, "PED::KNOCK_OFF_PED_PROP", "h,b,b,b,b->", target_ped, true, true, true, true)
                stripped_any = true
                break
            end
        end
    end

    -- Safe VISE 1.0.2.1 outfit collection tag-strip pipeline
    if has_native("MISC::_COPY_PED_OUTFIT_TO_COLLECTION")
        and has_native("MISC::_REMOVE_OUTFIT_COLLECTION_ITEMS_WITH_TAG")
        and has_native("MISC::_FORCE_APPLY_OUTFIT_FROM_COLLECTION_TO_PED")
    then
        local ok_col, col = pcall(vise.native.call, "MISC::_COPY_PED_OUTFIT_TO_COLLECTION", "h->i32", target_ped)
        if ok_col and type(col) == "number" and col ~= 0 then
            for _, tag_name in ipairs(tags) do
                local tag_hash = vise.joaat(tag_name)
                pcall(vise.native.call, "MISC::_REMOVE_OUTFIT_COLLECTION_ITEMS_WITH_TAG", "i32,u32->b", col, tag_hash)
            end
            pcall(vise.native.call, "MISC::_FORCE_APPLY_OUTFIT_FROM_COLLECTION_TO_PED", "h,i32->b", target_ped, col)
            if has_native("MISC::_RELEASE_OUTFIT_COLLECTION") then
                pcall(vise.native.call, "MISC::_RELEASE_OUTFIT_COLLECTION", "i32->", col)
            end
            stripped_any = true
        end
    end
    return stripped_any
end

local function do_catfish_strip_slot(slot_tag: string)
    local target = catfish_get_target_ped()
    if target == nil then
        hud_toast("Catfish", "No nearby ped found — tap Scan Nearby")
        return
    end
    catfish_strip_tags_on_ped(target, { slot_tag })
    hud_toast("Catfish", "Removed slot: " .. slot_tag)
end

local function do_catfish_strip_all()
    local target = catfish_get_target_ped()
    if target == nil then
        hud_toast("Catfish", "No nearby ped found — tap Scan Nearby")
        return
    end
    catfish_strip_tags_on_ped(target, CATFISH_ALL_SLOTS)
    hud_toast("Catfish", "Removed all clothing items!")
end

local function do_catfish_keep_undressed(explicit_on: boolean?)
    local target = catfish_get_target_ped()
    if target == nil then
        hud_toast("Catfish", "No nearby ped selected")
        return
    end
    local cur = catfish_keep_undressed_peds[target] == true
    local next_val = if explicit_on ~= nil then explicit_on else not cur
    if next_val then
        catfish_keep_undressed_peds[target] = true
        catfish_strip_tags_on_ped(target, CATFISH_ALL_SLOTS)
        hud_toast("Catfish", "Keep Undressed: ON for selected model")
    else
        catfish_keep_undressed_peds[target] = nil
        hud_toast("Catfish", "Keep Undressed: OFF")
    end
    catfish_publish_state()
end

local function tick_catfish_keep_undressed(dt: number)
    catfish_keep_timer += dt
    if catfish_keep_timer < 1.2 then
        return
    end
    catfish_keep_timer = 0.0
    local to_prune: { string } = {}
    for handle, _ in pairs(catfish_keep_undressed_peds) do
        if ViseHelpers.entity_exists(handle) then
            catfish_strip_tags_on_ped(handle, CATFISH_ALL_SLOTS)
        else
            table.insert(to_prune, handle)
        end
    end
    for _, h in ipairs(to_prune) do
        catfish_keep_undressed_peds[h] = nil
    end
end

-- ============================================================================
-- Command Dispatcher (invoked strictly inside vise.on_tick)
-- ============================================================================

local function dispatch_command(q: QueuedCmd)
    local cmd = q.cmd
    if cmd == "toast" and type(q.msg) == "string" then
        hud_toast("FruitBowl", q.msg)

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
    elseif cmd == "matcha_god_mode" then
        do_matcha_god_mode(q.on)

    -- Ammu-Nation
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
    elseif cmd == "ricer_spawn_veh" and type(q.model) == "string" then
        do_ricer_spawn_veh(q.model)
    elseif cmd == "ricer_no_trackers" then
        do_ricer_no_trackers(q.on)

    -- FLEECA (Wallet, BuckMe bank and stash)
    elseif cmd == "fleeca_sync" then
        do_fleeca_sync()
    elseif cmd == "fleeca_delta" and type(q.bucket) == "string" and type(q.amount) == "number" then
        do_fleeca_delta(q.bucket, q.amount)
    elseif cmd == "ammu_throwables" then
        local accepted = 0
        for _, name in ipairs({ "frag_grenade", "molotov", "sticky_bomb" }) do
            if fb_give_weapon_hash(KEROSENE_EXTRA_WEAPONS[name], 10) then accepted += 1 end
        end
        hud_toast("Ammu-Nation", string.format("%d/3 throwable requests accepted", accepted))
    elseif cmd == "ammu_shocker" then
        local accepted = fb_give_weapon_hash(KEROSENE_EXTRA_WEAPONS.coil_shocker, 25)
        hud_toast("Ammu-Nation", if accepted then "Shocker request accepted" else "Inventory unavailable")

    -- vcOS Third-Party Control Panel sync via BOTH vise.events (live IPC) and vise.storage
    elseif cmd == "vcos_cfg" then
        if not in_range(q.filter,0,3) or (q.filter :: number)%1 ~= 0 then q.filter=nil end
        if not in_range(q.radius,6,30) then q.radius=nil end
        if not in_range(q.ui_scale,70,145) then q.ui_scale=nil end
        if not q.filter and not q.radius and not q.ui_scale then return end
        if type(vise.storage) == "table" and type(vise.storage.set) == "function" then
            if type(q.filter) == "number" then
                pcall(vise.storage.set, "vcos_scan_filter", q.filter)
            end
            if type(q.radius) == "number" then
                pcall(vise.storage.set, "vcos_scan_radius", q.radius)
            end
            if type(q.ui_scale) == "number" then
                pcall(vise.storage.set, "vcos_ui_scale", q.ui_scale)
            end
        end
        if type(vise.events) == "table" and type(vise.events.emit) == "function" then
            pcall(vise.events.emit, "vcos_cfg", { filter = q.filter, radius = q.radius, ui_scale = q.ui_scale })
        end
        local details: { string } = {}
        if q.filter then
            local labels = { "All Targets", "Peds Only", "Vehicles Only", "Devices Only" }
            table.insert(details, labels[q.filter + 1])
        end
        if q.radius then table.insert(details, string.format("%dm", q.radius)) end
        if q.ui_scale then table.insert(details, string.format("%d%%", q.ui_scale)) end
        hud_toast("vcOS", table.concat(details, " | "))

    -- VISE v0.9.8: Live red unread dot on the FruitBowl home tile (`app_dot`)
    elseif cmd == "tile_dot" then
        local on = q.on == true
        if type(vise.gameui) == "table" and type(vise.gameui.phone) == "table" and type(vise.gameui.phone.app_dot) == "function" then
            pcall(vise.gameui.phone.app_dot, 0x4C415001, on)
        end

    -- VISE v0.9.8: Real `vise.gameui.phone.message_send(thread, body)` API
    -- Note: tile_dot is strictly reserved for FruitBowl app updates.
    elseif cmd == "sms_alert" and type(q.msg) == "string" then
        local sender = "FruitBowl"
        if type(vise.gameui) == "table" and type(vise.gameui.phone) == "table" and type(vise.gameui.phone.message_send) == "function" then
            pcall(vise.gameui.phone.message_send, sender, q.msg)
        else
            hud_toast(sender, q.msg)
        end

    -- Catfish (Ped & Animal Spawner + Safe Nearby Ped Clothing Control)
    elseif cmd == "catfish_spawn" and type(q.model) == "string" then
        do_catfish_spawn(q.model)
    elseif cmd == "catfish_despawn_last" then
        do_catfish_despawn_last()
    elseif cmd == "catfish_despawn_all" then
        do_catfish_despawn_all()
    elseif cmd == "catfish_scan_nearby" then
        do_catfish_scan_nearby()
    elseif cmd == "catfish_select_nearby" and type(q.idx) == "number" then
        do_catfish_select_nearby(q.idx)
    elseif cmd == "catfish_strip_slot" and type(q.slot) == "string" then
        do_catfish_strip_slot(q.slot)
    elseif cmd == "catfish_strip_all" then
        do_catfish_strip_all()
    elseif cmd == "catfish_keep_undressed" then
        do_catfish_keep_undressed(q.on)
    end
end

-- ============================================================================
-- Real-time VISE Event Bus Handler (`ifruit-companion.asi` -> `fruitbowl.luau`)
-- ============================================================================

local function parse_json_str(raw: string, key: string): string?
    local value = string.match(raw, '"' .. key .. '"%s*:%s*"([^"]*)"')
    return value
end

local function parse_json_num(raw: string, key: string): number?
    local s = string.match(raw, '"' .. key .. '"%s*:%s*([%-]?%d+%.?%d*[eE]?[+%-]?%d*)%s*[,}]')
    if s ~= nil then
        return tonumber(s)
    end
    return nil
end

local function too_long(value: string?, limit: number): boolean
    return value ~= nil and string.len(value) > limit
end

if vise.events then
    pcall(vise.events.on, "fruitbowl:cmd", function(payload: any)
        if #cmd_queue >= 48 or (type(payload) == "string" and #payload > 4096) then return end
        local cmd: string? = nil
        local msg: string? = nil
        local weather: string? = nil
        local hour: number? = nil
        local level: number? = nil
        local on_val: boolean? = nil
        local model: string? = nil
        local bucket: string? = nil
        local amount: number? = nil
        local slot: string? = nil
        local idx: number? = nil
        local filter: number? = nil
        local radius: number? = nil
        local ui_scale: number? = nil

        if type(payload) == "table" then
            if type(payload.cmd) == "string" then cmd = payload.cmd end
            if type(payload.msg) == "string" then msg = payload.msg end
            if type(payload.weather) == "string" then weather = payload.weather end
            if type(payload.hour) == "number" then hour = payload.hour end
            if type(payload.level) == "number" then level = payload.level end
            if type(payload.on) == "boolean" then on_val = payload.on end
            if type(payload.model) == "string" then model = payload.model end
            if type(payload.bucket) == "string" then bucket = payload.bucket end
            if type(payload.amount) == "number" then amount = payload.amount end
            if type(payload.slot) == "string" then slot = payload.slot end
            if type(payload.idx) == "number" then idx = payload.idx end
            if type(payload.filter) == "number" then filter = payload.filter end
            if type(payload.radius) == "number" then radius = payload.radius end
            if type(payload.ui_scale) == "number" then ui_scale = payload.ui_scale end
        elseif type(payload) == "string" then
            cmd = parse_json_str(payload, "cmd")
            msg = parse_json_str(payload, "msg")
            weather = parse_json_str(payload, "weather")
            hour = parse_json_num(payload, "hour")
            level = parse_json_num(payload, "level")
            model = parse_json_str(payload, "model")
            bucket = parse_json_str(payload, "bucket")
            amount = parse_json_num(payload, "amount")
            slot = parse_json_str(payload, "slot")
            idx = parse_json_num(payload, "idx")
            filter = parse_json_num(payload, "filter")
            radius = parse_json_num(payload, "radius")
            ui_scale = parse_json_num(payload, "ui_scale")
            if string.find(payload, '"on"%s*:%s*true') ~= nil then
                on_val = true
            elseif string.find(payload, '"on"%s*:%s*false') ~= nil then
                on_val = false
            end
        end

        if not cmd or too_long(cmd, 48) then return end
        if too_long(msg, 240) or too_long(weather, 32) or too_long(bucket, 16) then return end
        if too_long(slot, 64) or (idx and (not in_range(idx, 1, 6) or idx % 1 ~= 0)) then return end
        if model and (too_long(model, 96) or not string.match(model, "^[%w_]+$")) then return end
        if hour and (not in_range(hour, 0, 23) or hour % 1 ~= 0) then return end
        if level and not in_range(level,-100,100) then return end
        if amount and (not in_range(amount, -999999999, 999999999) or amount % 1 ~= 0) then return end
        if cmd ~= "" then
            table.insert(cmd_queue, {
                cmd = cmd,
                msg = msg,
                weather = weather,
                hour = hour,
                level = level,
                on = on_val,
                model = model,
                bucket = bucket,
                amount = amount,
                slot = slot,
                idx = idx,
                filter = filter,
                radius = radius,
                ui_scale = ui_scale,
            })
        end
    end)
end

-- ============================================================================
-- Main Tick & Unload Lifecycle
-- ============================================================================

-- The flags below belong to one protagonist. Release only enabled effects.
-- Global weather and ammo cheats have their own cleanup in vise_helpers.
local function has_player_effects(): boolean
    return matcha_stamina_on or matcha_no_ragdoll_on or matcha_never_drown_on or matcha_one_punch_on
        or matcha_god_mode_on or inf_ammo_on or ammu_dmg_5x_on or ammu_no_crits_on
        or ricer_no_trackers_on or wanted_clear_timer > 0 or active_hop ~= nil
        or pending_ped ~= nil or pending_veh ~= nil
end

local function clear_player_effects()
    local ped = effect_owner
    effect_owner = nil
    if ped and ViseHelpers.entity_exists(ped) then
        if matcha_stamina_on then ViseHelpers.set_infinite_stamina(ped, false) end
        if matcha_no_ragdoll_on then ViseHelpers.set_no_ragdoll(ped, false) end
        if matcha_never_drown_on then ViseHelpers.set_never_drown(ped, false) end
        if matcha_one_punch_on or ammu_dmg_5x_on then ViseHelpers.set_outgoing_damage_multiplier(ped, 1.0) end
        if matcha_god_mode_on then pcall(vise.native.call, "ENTITY::SET_ENTITY_INVINCIBLE", "h,b->", ped, false) end
        if inf_ammo_on then
            ViseHelpers.set_infinite_ammo_all(ped, false)
            ViseHelpers.set_infinite_ammo_clip(ped, false)
        end
        if ammu_no_crits_on then ViseHelpers.set_no_critical_hits(ped, false) end
    end
    matcha_stamina_on, matcha_no_ragdoll_on, matcha_never_drown_on = false, false, false
    matcha_one_punch_on, matcha_god_mode_on = false, false
    inf_ammo_on, ammu_dmg_5x_on, ammu_no_crits_on = false, false, false
    wanted_clear_timer, ricer_no_trackers_on, active_hop = 0, false, nil
end

local play = Play.new({
    deliver = queue_vehicle,
    repair = do_ricer_repair,
    command = dispatch_command,
    balances = function()
        -- Read on open or explicit refresh. Never book a delta from the balance page.
        return {
            wallet = fleeca_query_bucket(FLEECA_WALLET_BUCKET),
            bank = fleeca_query_bucket(FLEECA_BANK_BUCKET),
            stash = fleeca_query_bucket(FLEECA_STASH_BUCKET),
        }
    end,
    pay = function(amount: number)
        local actual = transact(FLEECA_WALLET_BUCKET,amount)
        return actual
    end,
    filter = function(index: number)
        dispatch_command({cmd="vcos_cfg",filter=index})
    end,
})

if type(vise.events) == "table" and type(vise.events.on) == "function" then
    pcall(vise.events.on, "vcos:status", function(data: any) play:receiveIntel(data) end)
end

vise.ui.on_hud(function() play:draw() end)

vise.on_tick(function(dt: number)
    local step_dt = ViseHelpers.safe_dt(dt, 0.1)

    GameUI.update()
    if type(vise.gameui) == "table" and vise.gameui.available() then
        if not base_registered then
            retry_timer -= step_dt
            if retry_timer <= 0.0 then
                retry_timer = 3.0
                register_base_tiles()
            end
        end
    end

    if not has_player_effects() then effect_owner = nil end
    if vise.native.available() and (effect_owner ~= nil or #cmd_queue > 0) then
        local player = ViseHelpers.player_ped()
        if effect_owner and (player ~= effect_owner or ViseHelpers.is_player_switch_in_progress()) then
            clear_player_effects()
            if pending_ped then
                release_model(pending_ped.hash64)
                pending_ped = nil
            end
            if pending_veh then
                release_model(pending_veh.hash64)
                pending_veh = nil
            end
        end
        if #cmd_queue > 0 then effect_owner = player end
    end
    refresh_bank(step_dt)
    play:tick(step_dt)

    -- Drain queued fruitbowl:cmd events strictly on the script tick thread
    if #cmd_queue > 0 then
        local batch = cmd_queue
        cmd_queue = {}
        for _, q in ipairs(batch) do
            local ok, err = pcall(dispatch_command,q)
            if not ok then vise.log("[FruitBowl] Command failed "..q.cmd.." "..tostring(err)) end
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

    -- Ricer: Disable Trackers / Vehicle Theft Wanted
    if ricer_no_trackers_on then
        local ped = ViseHelpers.player_ped()
        if ped ~= nil then
            local veh = ViseHelpers.current_vehicle(ped)
            if veh ~= nil then
                apply_no_trackers_to_veh(veh)
                apply_clear_wanted(ped)
            end
        end
    end

    -- Ricer smooth multi-frame hydraulic hop
    if active_hop ~= nil then
        tick_ricer_hop(step_dt)
    end

    -- Ricer non-blocking vehicle spawn poll
    if pending_veh ~= nil then
        tick_ricer_veh_spawn(step_dt)
    end

    -- Catfish non-blocking ped/animal spawn poll & keep-undressed maintenance
    if pending_ped ~= nil then
        tick_catfish_ped_spawn(step_dt)
    end
    tick_catfish_keep_undressed(step_dt)
end)

vise.on_unload(function()
    play:unload()
    clear_player_effects()
    if pending_veh then
        release_model(pending_veh.hash64)
        pending_veh=nil
    end
    if pending_ped then
        release_model(pending_ped.hash64)
    end
    pending_ped=nil
    table.clear(cmd_queue)
    active_hop = nil
    wanted_clear_timer = 0.0

    if store_home_id ~= nil then
        pcall(function()
            GameUI.phone.remove("app", store_home_id)
        end)
        store_home_id = nil
    end

    ViseHelpers.cleanup()
end)
