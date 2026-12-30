--!strict
-- FruitBowl v1.4.0 — Native 3D iFruit Hub (VISE v1.2.0+ edition)
-- - Requires VISE >= 1.2.0 (ABI 1.11):
--     * Native GTA VI Pause -> Settings ("FruitBowl & Companion") via ifruit-companion.asi
--     * Software-rasterized 1-sprite PhoneApp Hub (UI.phone_surface + phone.overlay_set) with zero Frame-Gen flicker
--     * Callable native PhoneComms contacts (Ricer / Ammu-Nation / vcOS / FruitBowl) with zero boot hijack
--     * TimeCycle Visual Moods (vise.timecycle), Weapon Ballistics (vise.weapon.tuning), Vehicle Durability (vise.vehicle.durability)

local GameUI = require("game_ui")
local PhoneApp = require("phone_app")
local PhoneComms = require("phone_comms")
local UI = require("ui_kit")
local ViseHelpers = require("vise_helpers")
local ZeroDay = require("fruitbowl_dedsec")

local MIN_VISE_VERSION = "1.2.0"

local function fb_sms_notify(_contact_id: string, _body: string)
    -- Non-blocking: app transfers stay quiet via HUD toast; SMS is user-initiated via Contacts/Messages
end

local function fb_social_post(_author: string, _body: string)
    -- Disabled per user preference
end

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

local AMMO_ACQUIRE_REASON = 0xE5191663

local function fb_set_weapon_ammo(ped: string, weapon_hash: number, amount: number): boolean
    if not vise or not vise.native or not vise.native.available or not vise.native.available() then
        return false
    end
    local ammo_hash = 0
    if has_native("WEAPON::GET_PED_AMMO_TYPE_FROM_WEAPON") then
        local ok_at, at = pcall(vise.native.call, "WEAPON::GET_PED_AMMO_TYPE_FROM_WEAPON", "h,u32->u32", ped, weapon_hash)
        if ok_at and type(at) == "number" and at ~= 0 then
            ammo_hash = at
        end
    end
    if ammo_hash == 0 and has_native("WEAPON::_GET_DEFAULT_AMMO_TYPE_FOR_WEAPON") then
        local ok_dt, dt = pcall(vise.native.call, "WEAPON::_GET_DEFAULT_AMMO_TYPE_FOR_WEAPON", "u32->u32", weapon_hash)
        if ok_dt and type(dt) == "number" and dt ~= 0 then
            ammo_hash = dt
        end
    end
    if ammo_hash == 0 then
        return false
    end
    if has_native("WEAPON::IS_AMMO_VALID") then
        local ok_v, valid = pcall(vise.native.call, "WEAPON::IS_AMMO_VALID", "u32->b", ammo_hash)
        if ok_v and valid == false then
            return false
        end
    end
    local target = amount
    if has_native("WEAPON::GET_MAX_AMMO_BY_TYPE") then
        local max_buf = buffer.create(4)
        local ok_m, got_m = pcall(vise.native.call, "WEAPON::GET_MAX_AMMO_BY_TYPE", "h,buf,u32->b", ped, max_buf, ammo_hash)
        if ok_m and got_m == true then
            local cap = buffer.readi32(max_buf, 0)
            if cap > 0 then
                target = cap
            end
        end
    end
    if target <= 0 then
        return false
    end
    if has_native("WEAPON::SET_PED_AMMO_BY_TYPE") then
        local ok_set = pcall(vise.native.call, "WEAPON::SET_PED_AMMO_BY_TYPE", "h,u32,i32,u32->", ped, ammo_hash, target, AMMO_ACQUIRE_REASON)
        return ok_set
    end
    return false
end

local function fb_give_weapon_hash(hash_u32: number, ammo: number): boolean
    if not vise or not vise.native or not vise.native.available or not vise.native.available() then
        return false
    end
    local ped = ViseHelpers.player_ped()
    if ped == nil then
        return false
    end
    local gave = false
    if has_native("VISE::_GIVE_ITEM_TO_PED") then
        local ok, res = pcall(
            vise.native.call,
            "VISE::_GIVE_ITEM_TO_PED",
            "h,u32,i32,i32->i32",
            ped, hash_u32, 1, 2
        )
        gave = ok and res == 1
    end
    if ammo > 1 then
        fb_set_weapon_ammo(ped, hash_u32, ammo)
    end
    return gave
end

local fb_comms_init_done = false
local fb_panel_page: any = nil
local fb_panel_open = false
local FB_OVERLAY_TOKEN = 91042

local fb_tc_mood = "default"
local fb_wpn_dmg_scale = 1.0
local fb_wpn_no_spread = false
local fb_wpn_rapid_fire = false
local fb_wpn_base_dmg: { [number]: number } = {}
local fb_wpn_base_rof: { [number]: number } = {}
local fb_wpn_base_spread: { [number]: number } = {}
local fb_wpn_base_batch: { [number]: number } = {}

local function get_current_weapon_hash(ped: string): number?
    if has_native("WEAPON::GET_CURRENT_PED_WEAPON") then
        local cur_buf = buffer.create(4)
        local ok, equipped = pcall(vise.native.call, "WEAPON::GET_CURRENT_PED_WEAPON", "h,buf,i32,b->b", ped, cur_buf, 0, false)
        if ok and equipped == true then
            local wpn = buffer.readu32(cur_buf, 0)
            if wpn ~= 0 then
                return wpn
            end
        end
    end
    if has_native("WEAPON::GET_SELECTED_PED_WEAPON") then
        local ok_s, sel = pcall(vise.native.call, "WEAPON::GET_SELECTED_PED_WEAPON", "h->u32", ped)
        if ok_s and type(sel) == "number" and sel ~= 0 then
            return sel
        end
    end
    return nil
end

local function do_timecycle_mood(mood: string)
    fb_tc_mood = mood
    local tc = (vise :: any).timecycle
    if type(tc) ~= "table" or type(tc.is_available) ~= "function" or not tc.is_available() then
        hud_toast("TimeCycle", "TimeCycle bridge unavailable")
        return
    end
    pcall(tc.clear)
    if mood == "default" or mood == "" then
        hud_toast("TimeCycle", "Visual mood: Default")
        return
    end
    local function push(var_name: string, val: number)
        pcall(tc.set_var, { id = "fb_mood", var = var_name, value = val, alpha = 1.0, fade_seconds = 1.0 })
    end
    if mood == "neon_vice" then
        push("bloom", 4.5)
        push("light_pollution", 2.4)
        push("light_pollution_r", 0.95)
        push("light_pollution_g", 0.25)
        push("light_pollution_b", 0.88)
        push("contrast", 1.18)
        push("vignette", 1.15)
        hud_toast("TimeCycle", "Mood: Vice Neon")
    elseif mood == "noir" then
        push("desaturation", 0.05)
        push("contrast", 1.35)
        push("vignette", 1.55)
        push("film_grain", 0.42)
        hud_toast("TimeCycle", "Mood: Film Noir")
    elseif mood == "golden_hour" then
        push("sun_col_r", 1.0)
        push("sun_col_g", 0.62)
        push("sun_col_b", 0.28)
        push("bloom", 3.6)
        push("color_temp", -0.25)
        hud_toast("TimeCycle", "Mood: Golden Hour")
    elseif mood == "blackout" then
        push("light_pollution", 0.0)
        push("ambient_sky", 0.22)
        push("sun_intensity", 0.25)
        push("moon_intensity", 0.35)
        push("exposure_tweak", -0.35)
        hud_toast("TimeCycle", "Mood: City Blackout")
    end
end

local function apply_weapon_tuning_to_current()
    local wt = (vise :: any).weapon and (vise :: any).weapon.tuning
    if type(wt) ~= "table" or type(wt.is_available) ~= "function" or not wt.is_available() then
        return
    end
    local ped = ViseHelpers.player_ped()
    if ped == nil then return end
    local wpn = get_current_weapon_hash(ped)
    if wpn == nil then return end

    if fb_wpn_dmg_scale ~= 1.0 then
        local base = fb_wpn_base_dmg[wpn]
        if base == nil then
            local orig = wt.get_original_field(wpn, "damage")
            if type(orig) == "table" and type(orig.value) == "number" then
                base = orig.value
                fb_wpn_base_dmg[wpn] = base
            end
        end
        if type(base) == "number" then
            pcall(wt.set_field, wpn, "damage", base * fb_wpn_dmg_scale, true)
        end
    elseif fb_wpn_base_dmg[wpn] ~= nil then
        pcall(wt.reset_field, wpn, "damage")
        fb_wpn_base_dmg[wpn] = nil
    end

    if fb_wpn_no_spread then
        if fb_wpn_base_spread[wpn] == nil then
            local o1 = wt.get_original_field(wpn, "accuracy_spread")
            fb_wpn_base_spread[wpn] = if type(o1) == "table" and type(o1.value) == "number" then o1.value else 0.0
        end
        if fb_wpn_base_batch[wpn] == nil then
            local o2 = wt.get_original_field(wpn, "batch_spread")
            fb_wpn_base_batch[wpn] = if type(o2) == "table" and type(o2.value) == "number" then o2.value else 0.0
        end
        pcall(wt.set_field, wpn, "accuracy_spread", 0.0, true)
        pcall(wt.set_field, wpn, "batch_spread", 0.0, true)
    else
        if fb_wpn_base_spread[wpn] ~= nil then pcall(wt.reset_field, wpn, "accuracy_spread"); fb_wpn_base_spread[wpn] = nil end
        if fb_wpn_base_batch[wpn] ~= nil then pcall(wt.reset_field, wpn, "batch_spread"); fb_wpn_base_batch[wpn] = nil end
    end

    if fb_wpn_rapid_fire then
        local base = fb_wpn_base_rof[wpn]
        if base == nil then
            local orig = wt.get_original_field(wpn, "time_between_shots")
            if type(orig) == "table" and type(orig.value) == "number" then
                base = orig.value
                fb_wpn_base_rof[wpn] = base
            end
        end
        if type(base) == "number" and base > 0.04 then
            pcall(wt.set_field, wpn, "time_between_shots", math.max(0.03, base * 0.45), true)
        end
    elseif fb_wpn_base_rof[wpn] ~= nil then
        pcall(wt.reset_field, wpn, "time_between_shots")
        fb_wpn_base_rof[wpn] = nil
    end
end

local function do_veh_crumple_scale(scale: number)
    local vd = (vise :: any).vehicle and (vise :: any).vehicle.durability
    if type(vd) ~= "table" or type(vd.is_available) ~= "function" or not vd.is_available() then
        hud_toast("Vehicle", "Durability bridge unavailable")
        return
    end
    if math.abs(scale - 1.0) < 0.01 then
        pcall(vd.remove_crumple_rule, "fruitbowl_durability")
        hud_toast("Vehicle", "Chassis durability: Stock")
    else
        pcall(vd.add_crumple_rule, { id = "fruitbowl_durability", scale = scale })
        hud_toast("Vehicle", string.format("Chassis crumple scale: %.2fx", scale))
    end
end

local function set_fb_phone_overlay(on: boolean)
    fb_panel_open = on
    local gp = (vise :: any).gameui and (vise :: any).gameui.phone
    if type(gp) == "table" and type(gp.overlay_set) == "function" then
        pcall(gp.overlay_set, FB_OVERLAY_TOKEN, on, "FruitBowl")
    end
    if fb_panel_page ~= nil then
        if on then
            UI.phone_surface(true)
            fb_panel_page:open()
        else
            fb_panel_page:close()
        end
    end
end

local function init_fruitbowl_comms()
    -- Disabled for now per user request: Contacts/SMS UI currently reuses contact avatars
    -- and needs an interactive rework before re-enabling.
    fb_comms_init_done = true
end

local function init_vcos_control_app()
    if fb_panel_page ~= nil then return end
    UI.phone_surface(true)
    fb_panel_page = UI.page({
        title = "FruitBowl",
        save = "fruitbowl_phone_ui",
        on_close = function()
            fb_panel_open = false
            local gp = (vise :: any).gameui and (vise :: any).gameui.phone
            if type(gp) == "table" and type(gp.overlay_set) == "function" then
                pcall(gp.overlay_set, FB_OVERLAY_TOKEN, false, "FruitBowl")
            end
        end,
        tabs = {
            { name = "Mods", rows = {
                UI.header("Matcha & Combat"),
                UI.action("Heal + Full Armor", function() table.insert(cmd_queue, { cmd = "matcha_full" }) end),
                UI.action("Clear Wanted Level", function() table.insert(cmd_queue, { cmd = "matcha_clear_wanted" }) end),
                UI.action("Refill Ammo + Shocker", function()
                    table.insert(cmd_queue, { cmd = "ammu_refill_all" })
                    table.insert(cmd_queue, { cmd = "ammu_shocker" })
                end),
                UI.header("Vehicle & Repair"),
                UI.action("Repair & Clean Vehicle", function() table.insert(cmd_queue, { cmd = "ricer_repair" }) end),
                UI.choice("Chassis Durability", { "Stock", "Reinforced", "Tank" }, 1, function(_, idx)
                    local s = if idx == 2 then 0.35 elseif idx == 3 then 0.05 else 1.0
                    table.insert(cmd_queue, { cmd = "veh_crumple_scale", amount = s })
                end),
            } },
            { name = "Atmosphere", rows = {
                UI.header("VISE 1.2.0 TimeCycle"),
                UI.choice("Visual Mood", { "Default", "Vice Neon", "Film Noir", "Golden Hour", "Blackout" }, 1, function(_, idx)
                    local ids = { "default", "neon_vice", "noir", "golden_hour", "blackout" }
                    table.insert(cmd_queue, { cmd = "timecycle_mood", weather = ids[idx] or "default" })
                end),
                UI.action("Toggle ZeroDay Breach", function() table.insert(cmd_queue, { cmd = "dedsec_start", slot = "cred_heist" }) end),
            } },
        },
    })
    -- Settings live exclusively in Pause -> VISE PLUGINS -> FruitBowl & Companion (no F7 UI.register)
end

-- ============================================================================
-- Constants & App Metadata
-- ============================================================================

local HOP_DURATION = 0.38
local HOP_V0 = 12.6 -- m/s initial upward velocity (0.5 * v0 * 0.38 = ~2.39m smooth ease-out arc)
local HOP_G = HOP_V0 / HOP_DURATION

local WANTED_CLEAR_DURATION = 1.5

-- ============================================================================
-- Runtime State
-- ============================================================================

local store_home_id: number? = nil
local base_registered = false
local retry_timer = 0.0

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
        if type(GameUI.notice) == "function" then
            GameUI.notice({ kind = "toast", title = title, body = body })
        end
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
            on_open = function()
                if fb_panel_page ~= nil then
                    set_fb_phone_overlay(true)
                end
            end,
        })
        if type(id) == "number" then
            store_home_id = id
            vise.log("[FruitBowl] FruitBowl tile registered (slot 12)")
            base_registered = true
            init_fruitbowl_comms()
            init_vcos_control_app()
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
        fb_sms_notify("ammu", "Ammu-Nation: Longarm carry limit raised to 10.")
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

-- Verified GTA VI 1.0.2.1 Weapon Catalog (from Kerosene weapons.txt)
local AMMU_WEAPON_CATALOG: { [string]: { hash: number, ammo: number, label: string } } = {
    -- Pistols & Revolvers
    k17      = { hash = 0x5875B5DC, ammo = 250, label = "Klose K17" },
    kalinga  = { hash = 0x29EB8AE0, ammo = 150, label = "Fairview Kalinga .50" },
    duke1922 = { hash = 0x63701876, ammo = 200, label = "Duke 1922" },
    k17mcd   = { hash = 0x58A6DAA2, ammo = 300, label = "Klose K17 MCD" },
    mustang  = { hash = 0x63900E61, ammo = 120, label = "Duke Mustang .357" },
    akulus   = { hash = 0xA96D4140, ammo = 120, label = "Scorpio Akulus .44" },
    -- SMGs
    pd90     = { hash = 0x78F78BAD, ammo = 400, label = "AdB PD-90" },
    vf5      = { hash = 0x9B877501, ammo = 400, label = "Vom Feuer VF5" },
    w10      = { hash = 0x241C85A2, ammo = 400, label = "Wortham W-10" },
    vatra    = { hash = 0x5EA6E528, ammo = 400, label = "BZI Vatra" },
    -- Rifles
    duke556  = { hash = 0x298D4E30, ammo = 450, label = "Duke 556" },
    kz59     = { hash = 0x5DD5E66D, ammo = 450, label = "Kozlov KZ-59" },
    vfg1     = { hash = 0xB371B958, ammo = 450, label = "Vom Feuer VF-G1" },
    heathen  = { hash = 0x1CDD313E, ammo = 450, label = "Hillinger Heathen" },
    adbfra   = { hash = 0xD20C3144, ammo = 400, label = "AdB FRA" },
    -- Shotguns
    m850     = { hash = 0xF238661C, ammo = 120, label = "Moreland 850" },
    comshot  = { hash = 0x8A47693C, ammo = 120, label = "Goodwin Comshot 12" },
    kvga12   = { hash = 0x62315124, ammo = 160, label = "Kozlov KVGA-12" },
    drifter  = { hash = 0x3A7F4DE1, ammo = 100, label = "Shrewsbury Drifter" },
    -- Snipers & Heavy
    ff50     = { hash = 0xF6F083A9, ammo = 80,  label = "Fairview FF-50" },
    sms01    = { hash = 0xC4E9D4ED, ammo = 80,  label = "Shrewsbury SMS-01" },
    m350     = { hash = 0xD1882243, ammo = 600, label = "AdB M350 LMG" },
    glr40    = { hash = 0x7115D13A, ammo = 30,  label = "Deever Tech GLR40" },
    hat      = { hash = 0x1FEF3CBD, ammo = 15,  label = "Hauners H-AT Rocket" },
    -- Throwables & Melee
    frag     = { hash = 0xC24E18BF, ammo = 10,  label = "Frag Grenade" },
    molotov  = { hash = 0x517AB3F0, ammo = 10,  label = "Molotov" },
    sticky   = { hash = 0x25EAE03C, ammo = 10,  label = "Sticky Bomb" },
    flash    = { hash = 0x82ACE2D4, ammo = 10,  label = "Flash Grenade" },
    shocker  = { hash = 0xF591E1D5, ammo = 25,  label = "Coil Shocker" },
    machete  = { hash = 0xED6E6008, ammo = 1,   label = "Machete" },
    bat      = { hash = 0x29E48687, ammo = 1,   label = "Baseball Bat" },
}

local function do_ammu_give(key: string)
    local w = AMMU_WEAPON_CATALOG[key]
    if w == nil then return end
    if fb_give_weapon_hash(w.hash, w.ammo) then
        hud_toast("Ammu-Nation", "Delivered " .. w.label)
    else
        hud_toast("Ammu-Nation", "Could not deliver " .. w.label)
    end
end

local function do_ammu_refill_all()
    local ped = ViseHelpers.player_ped()
    if ped == nil then return end
    local count = 0
    if has_native("WEAPON::_REFILL_AMMO_IN_CURRENT_PED_WEAPON") then
        local ok_ref, ref_ok = pcall(vise.native.call, "WEAPON::_REFILL_AMMO_IN_CURRENT_PED_WEAPON", "h->b", ped)
        if ok_ref and ref_ok == true then
            count += 1
        end
    end
    local seen_weapons: { [number]: boolean } = {}
    for _, w in pairs(AMMU_WEAPON_CATALOG) do
        if w.ammo > 1 and not seen_weapons[w.hash] then
            local ok_has, has = pcall(vise.native.call, "WEAPON::HAS_PED_GOT_WEAPON", "h,u32,i32,b->b", ped, w.hash, 0, false)
            if ok_has and has == true then
                seen_weapons[w.hash] = true
                if fb_set_weapon_ammo(ped, w.hash, w.ammo) then
                    count += 1
                end
            end
        end
    end
    -- Also top up whatever weapon is currently in hand
    local cur_w = get_current_weapon_hash(ped)
    if cur_w ~= nil and not seen_weapons[cur_w] then
        if fb_set_weapon_ammo(ped, cur_w, 500) then
            count += 1
        end
    end
    hud_toast("Ammu-Nation", if count > 0 then "Refilled all weapon ammo!" else "Ammo topped up!")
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
        ViseHelpers.set_weather(nil)
        hud_toast("Enki", "Restored dynamic Leonida weather")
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
    if enki_wind_on then
        fb_social_post("Enki Weather", "Hurricane Warning: 25 m/s winds active across Leonida.")
    end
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
    hud_toast("Ricer", "Jump!")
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
    if hop.elapsed >= 0.14 then
        active_hop = nil
        return
    end

    -- Preserve 100% of current forward/backward/sideways velocity while applying upward jump impulse
    local ok_v, vx, vy, vz = ViseHelpers.entity_velocity(hop.veh, -1)
    if not ok_v then
        vx, vy, vz = 0.0, 0.0, 0.0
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
    ViseHelpers.set_petrol_level_fraction(veh, 1.0)
    hud_toast("Ricer", "Fuel tank topped off (100%)!")
end

local function spawn_ricer_veh_now(model_name: string, hash64: string)
    local ped = ViseHelpers.player_ped()
    if ped == nil then
        return
    end
    local ok_pos, px, py, pz = ViseHelpers.entity_coords(ped, true)
    if not ok_pos then
        return
    end
    local ok_h, heading = ViseHelpers.entity_heading(ped)
    local h_rad = if ok_h then heading else 0.0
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
    if has_native("STREAMING::SET_MODEL_AS_NO_LONGER_NEEDED") then
        pcall(vise.native.call, "STREAMING::SET_MODEL_AS_NO_LONGER_NEEDED", "u64->", hash64)
    end
    if ok_c and acc == 1 then
        if ricer_no_trackers_on then
            apply_clear_wanted(ped)
            wanted_clear_timer = 2.0
        end
        hud_toast("Ricer", "Spawned " .. model_name .. "!")
    else
        hud_toast("Ricer", "Spawn rejected for " .. model_name)
    end
end

local function do_ricer_spawn_veh(model_name: string)
    if not has_native("VISE::_CREATE_VEHICLE") then
        hud_toast("Ricer", "VISE::_CREATE_VEHICLE unavailable")
        return
    end
    local hash64 = ViseHelpers.model_hash64(model_name)
    if type(hash64) ~= "string" or hash64 == "" then
        hud_toast("Ricer", "Invalid vehicle model: " .. model_name)
        return
    end
    if has_native("STREAMING::REQUEST_MODEL") then
        pcall(vise.native.call, "STREAMING::REQUEST_MODEL", "u64->", hash64)
    end
    -- Fast path: if model is already resident in memory, spawn immediately on this tick!
    if has_native("STREAMING::HAS_MODEL_LOADED") then
        local ok, res = pcall(vise.native.call, "STREAMING::HAS_MODEL_LOADED", "u64->b", hash64)
        if ok and res == true then
            pending_veh = nil
            spawn_ricer_veh_now(model_name, hash64)
            return
        end
    end
    pending_veh = {
        model = model_name,
        hash64 = hash64,
        elapsed = 0.0,
    }
    hud_toast("Ricer", "Loading " .. model_name .. "...")
end

local function tick_ricer_veh_spawn(dt: number)
    local pv = pending_veh
    if pv == nil then
        return
    end
    pv.elapsed += dt
    local loaded = true
    if has_native("STREAMING::HAS_MODEL_LOADED") then
        local ok, res = pcall(vise.native.call, "STREAMING::HAS_MODEL_LOADED", "u64->b", pv.hash64)
        loaded = ok and res == true
    end
    if not loaded then
        if pv.elapsed < 2.5 then
            if has_native("STREAMING::REQUEST_MODEL") then
                pcall(vise.native.call, "STREAMING::REQUEST_MODEL", "u64->", pv.hash64)
            end
            return
        end
        pending_veh = nil
        if has_native("STREAMING::SET_MODEL_AS_NO_LONGER_NEEDED") then
            pcall(vise.native.call, "STREAMING::SET_MODEL_AS_NO_LONGER_NEEDED", "u64->", pv.hash64)
        end
        hud_toast("Ricer", "Model load timed out: " .. pv.model)
        return
    end

    pending_veh = nil
    spawn_ricer_veh_now(pv.model, pv.hash64)
end

-- ============================================================================
-- 6. FLEECA — Wallet Cash, BuckMe Bank & Stash (VISE::_ADD_CASH)
-- ============================================================================

local function fleeca_query_bucket(bucket_hash: number): number?
    if not has_native("VISE::_ADD_CASH") then
        return nil
    end
    local ok, bal = pcall(vise.native.call, "VISE::_ADD_CASH", "u32,i64->i64", bucket_hash, 0)
    if ok and type(bal) == "number" then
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

local function do_fleeca_delta(bucket_name: string, raw_amount: number)
    if not has_native("VISE::_ADD_CASH") then
        hud_toast("Fleeca", "VISE::_ADD_CASH unavailable")
        return
    end
    local bucket_hash = FLEECA_WALLET_BUCKET
    local label = "Wallet Cash"
    if bucket_name == "bank" or bucket_name == "buckme" then
        bucket_hash = FLEECA_BANK_BUCKET
        label = "BuckMe Bank"
    elseif bucket_name == "stash" then
        bucket_hash = FLEECA_STASH_BUCKET
        label = "Stash"
    end

    local delta = math.floor(raw_amount)
    -- Protect BuckMe purchases by capping Wallet Cash at $1,000,000
    if bucket_hash == FLEECA_WALLET_BUCKET and delta > 0 then
        local cur = fleeca_query_bucket(FLEECA_WALLET_BUCKET) or 0
        if cur >= FLEECA_WALLET_MAX then
            hud_toast("Fleeca", "Wallet already at $1,000,000 BuckMe-safe cap!")
            do_fleeca_sync()
            return
        end
        if cur + delta > FLEECA_WALLET_MAX then
            delta = FLEECA_WALLET_MAX - cur
        end
    end

    local ok, new_bal = pcall(vise.native.call, "VISE::_ADD_CASH", "u32,i64->i64", bucket_hash, delta)
    if ok and type(new_bal) == "number" then
        local sign = if delta >= 0 then "+" else ""
        local msg = string.format("%s %s$%d (Bal: $%d)", label, sign, delta, math.floor(new_bal))
        hud_toast("Fleeca", msg)
        fb_sms_notify("fleeca", "Fleeca Alert: " .. msg)
    else
        hud_toast("Fleeca", "Transaction failed for " .. label)
    end
    do_fleeca_sync()
end

-- ============================================================================
-- 7. Catfish — Ped & Animal Spawner + Safe Nearby Ped Clothing Control
-- ============================================================================

local function make_handle_buf(handle: string): buffer
    local b = buffer.create(16)
    buffer.writestring(b, 0, handle, math.min(16, #handle))
    return b
end

local function catfish_safe_delete_ped(handle: string): boolean
    if not ViseHelpers.entity_exists(handle) then
        return true
    end
    pcall(vise.native.call, "ENTITY::SET_ENTITY_AS_MISSION_ENTITY", "h,b,b->", handle, true, true)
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

local function catfish_find_closest_ped_at(x: number, y: number, z: number, radius: number): string?
    if not has_native("PED::GET_CLOSEST_PED") then
        return nil
    end
    local out_ped = buffer.create(16)
    local ok, found = pcall(
        vise.native.call,
        "PED::GET_CLOSEST_PED",
        "v3,f32,b,b,buf,b,b,b,b->b",
        x, y, z, radius,
        true, true, out_ped, false, false, false, false
    )
    if not ok or found ~= true then
        return nil
    end
    local cand = buffer.readstring(out_ped, 0, 16)
    if not vise.native.handle_valid(cand) then
        return nil
    end
    local player = ViseHelpers.player_ped()
    if player ~= nil and cand == player then
        return nil
    end
    if not ViseHelpers.entity_exists(cand) then
        return nil
    end
    return cand
end

local function do_catfish_spawn(model_name: string)
    if not has_native("VISE::_CREATE_PED") then
        hud_toast("Catfish", "VISE::_CREATE_PED unavailable")
        return
    end
    local hash64 = ViseHelpers.model_hash64(model_name)
    if type(hash64) ~= "string" or hash64 == "" then
        hud_toast("Catfish", "Invalid model: " .. model_name)
        return
    end
    if has_native("STREAMING::REQUEST_MODEL") then
        pcall(vise.native.call, "STREAMING::REQUEST_MODEL", "u64->", hash64)
    end
    pending_ped = {
        model = model_name,
        hash64 = hash64,
        elapsed = 0.0,
        queued = false,
        sx = 0.0,
        sy = 0.0,
        sz = 0.0,
    }
    hud_toast("Catfish", "Loading " .. model_name .. "...")
end

local function tick_catfish_ped_spawn(dt: number)
    local pp = pending_ped
    if pp == nil then
        return
    end
    pp.elapsed += dt

    if not pp.queued then
        local loaded = true
        if has_native("STREAMING::HAS_MODEL_LOADED") then
            local ok, res = pcall(vise.native.call, "STREAMING::HAS_MODEL_LOADED", "u64->b", pp.hash64)
            loaded = ok and res == true
        end
        if not loaded then
            if pp.elapsed < 2.5 then
                if has_native("STREAMING::REQUEST_MODEL") then
                    pcall(vise.native.call, "STREAMING::REQUEST_MODEL", "u64->", pp.hash64)
                end
                return
            end
            pending_ped = nil
            if has_native("STREAMING::SET_MODEL_AS_NO_LONGER_NEEDED") then
                pcall(vise.native.call, "STREAMING::SET_MODEL_AS_NO_LONGER_NEEDED", "u64->", pp.hash64)
            end
            hud_toast("Catfish", "Model timed out: " .. pp.model)
            return
        end

        local ped = ViseHelpers.player_ped()
        if ped == nil then
            pending_ped = nil
            return
        end
        local ok_pos, px, py, pz = ViseHelpers.entity_coords(ped, true)
        if not ok_pos then
            pending_ped = nil
            return
        end
        local ok_h, heading = ViseHelpers.entity_heading(ped)
        local h_rad = if ok_h then heading else 0.0
        pp.sx = px - math.sin(h_rad) * 3.0
        pp.sy = py + math.cos(h_rad) * 3.0
        pp.sz = pz

        local ok_c, acc = pcall(
            vise.native.call,
            "VISE::_CREATE_PED",
            "u64,v3,f32->i32",
            pp.hash64,
            pp.sx,
            pp.sy,
            pp.sz,
            h_rad + math.pi
        )
        if not (ok_c and acc == 1) then
            pending_ped = nil
            if has_native("STREAMING::SET_MODEL_AS_NO_LONGER_NEEDED") then
                pcall(vise.native.call, "STREAMING::SET_MODEL_AS_NO_LONGER_NEEDED", "u64->", pp.hash64)
            end
            hud_toast("Catfish", "Spawn rejected: " .. pp.model)
            return
        end
        pp.queued = true
        pp.elapsed = 0.0
        return
    end

    -- Poll briefly for the spawned ped handle so Despawn Last/All works cleanly
    local found = catfish_find_closest_ped_at(pp.sx, pp.sy, pp.sz, 5.0)
    if found ~= nil then
        table.insert(catfish_spawned, { handle = found, model = pp.model })
        pending_ped = nil
        if has_native("STREAMING::SET_MODEL_AS_NO_LONGER_NEEDED") then
            pcall(vise.native.call, "STREAMING::SET_MODEL_AS_NO_LONGER_NEEDED", "u64->", pp.hash64)
        end
        hud_toast("Catfish", "Spawned " .. pp.model .. " (#" .. tostring(#catfish_spawned) .. ")")
        catfish_publish_state()
    elseif pp.elapsed >= 1.5 then
        pending_ped = nil
        if has_native("STREAMING::SET_MODEL_AS_NO_LONGER_NEEDED") then
            pcall(vise.native.call, "STREAMING::SET_MODEL_AS_NO_LONGER_NEEDED", "u64->", pp.hash64)
        end
        hud_toast("Catfish", "Spawned " .. pp.model .. "!")
        catfish_publish_state()
    end
end

local function do_catfish_despawn_last()
    while #catfish_spawned > 0 do
        local last = table.remove(catfish_spawned)
        if last ~= nil then
            catfish_keep_undressed_peds[last.handle] = nil
            if ViseHelpers.entity_exists(last.handle) then
                catfish_safe_delete_ped(last.handle)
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
        if ViseHelpers.entity_exists(item.handle) then
            catfish_safe_delete_ped(item.handle)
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
    elseif cmd == "ammu_refill_all" then
        do_ammu_refill_all()
    elseif cmd == "ammu_give" and type(q.model) == "string" then
        do_ammu_give(q.model)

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

    -- FLEECA (Wallet / BuckMe Bank / Stash via VISE::_ADD_CASH)
    elseif cmd == "fleeca_sync" then
        do_fleeca_sync()
    elseif cmd == "fleeca_delta" and type(q.bucket) == "string" and type(q.amount) == "number" then
        do_fleeca_delta(q.bucket, q.amount)
    elseif cmd == "ammu_throwables" then
        fb_give_weapon_hash(KEROSENE_EXTRA_WEAPONS.frag_grenade, 10)
        fb_give_weapon_hash(KEROSENE_EXTRA_WEAPONS.molotov, 10)
        fb_give_weapon_hash(KEROSENE_EXTRA_WEAPONS.sticky_bomb, 10)
        hud_toast("Ammu-Nation", "Dropped Frags, Molotovs & Sticky Bombs!")
    elseif cmd == "ammu_shocker" then
        fb_give_weapon_hash(KEROSENE_EXTRA_WEAPONS.coil_shocker, 25)
        hud_toast("Ammu-Nation", "Delivered Coil Shocker!")

    -- vcOS Third-Party Control Panel sync via BOTH vise.events (live IPC) and vise.storage
    elseif cmd == "vcos_cfg" then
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
        local flabel = if q.filter == 1 then "Peds Only" elseif q.filter == 2 then "Vehicles Only" else "All Targets"
        local slabel = if type(q.ui_scale) == "number" then string.format(" | %d%%", math.floor(q.ui_scale)) else ""
        hud_toast("vcOS", string.format("%s | %dm%s", flabel, math.floor(q.radius or 14), slabel))

    elseif cmd == "dedsec_start" and type(q.slot) == "string" then
        -- Cleanly stow the phone (never UIAPPS::_CLOSE_ALL_UIAPPS which blanks out the phone!)
        local me = ViseHelpers.player_ped()
        if me ~= nil then
            pcall(vise.native.call, "MOBILE::_DESTROY_MOBILE_PHONE_FOR_PED", "h->", me)
        end
        ZeroDay.start(q.slot)
    elseif cmd == "dedsec_abort" then
        ZeroDay.abort()
    elseif cmd == "blips_cfg" then
        if type(vise.events) == "table" and type(vise.events.emit) == "function" then
            pcall(vise.events.emit, "enemyblips:cfg", {
                white = q.white,
                enemies = q.enemies,
                police = q.police,
                story = q.story,
            })
        end
        hud_toast("EnemyBlips", "Minimap blip filters updated")

    -- VISE v1.2.0 TimeCycle, Weapon Ballistics, Vehicle Durability
    elseif cmd == "timecycle_mood" and type(q.weather) == "string" then
        do_timecycle_mood(q.weather)
    elseif cmd == "weapon_dmg_scale" and type(q.amount) == "number" then
        fb_wpn_dmg_scale = q.amount
        apply_weapon_tuning_to_current()
        hud_toast("Ammu-Nation", string.format("Weapon damage scale: %.1fx", fb_wpn_dmg_scale))
    elseif cmd == "weapon_no_spread" then
        fb_wpn_no_spread = q.on == true
        apply_weapon_tuning_to_current()
        hud_toast("Ammu-Nation", "Zero Spread: " .. (if fb_wpn_no_spread then "ON" else "OFF"))
    elseif cmd == "weapon_rapid_fire" then
        fb_wpn_rapid_fire = q.on == true
        apply_weapon_tuning_to_current()
        hud_toast("Ammu-Nation", "Rapid Fire: " .. (if fb_wpn_rapid_fire then "ON" else "OFF"))
    elseif cmd == "veh_crumple_scale" and type(q.amount) == "number" then
        do_veh_crumple_scale(q.amount)
    elseif cmd == "veh_no_eject" then
        local vd = (vise :: any).vehicle and (vise :: any).vehicle.durability
        if type(vd) == "table" and type(vd.set_bulletproof_windscreen_eject_safe) == "function" then
            pcall(vd.set_bulletproof_windscreen_eject_safe, q.on == true)
            hud_toast("Vehicle", "Windscreen Eject Safe: " .. (if q.on == true then "ON" else "OFF"))
        end
    elseif cmd == "veh_crash_glass" then
        local vd = (vise :: any).vehicle and (vise :: any).vehicle.durability
        if type(vd) == "table" and type(vd.set_bulletproof_glass_crash_safe) == "function" then
            pcall(vd.set_bulletproof_glass_crash_safe, q.on == true)
            hud_toast("Vehicle", "Crash-Proof Glass: " .. (if q.on == true then "ON" else "OFF"))
        end

    -- Live Map Tap-to-Teleport from IRL Companion
    elseif cmd == "teleport" and type(q.x) == "number" and type(q.y) == "number" then
        local ok_p, ped = ViseHelpers.player_ped()
        if ok_p and ped ~= nil then
            local tz = if type(q.z) == "number" then q.z else 50.0
            pcall(function()
                vise.native.call("ENTITY::SET_ENTITY_COORDS_NO_OFFSET", ped, q.x, q.y, tz, false, false, false)
            end)
            hud_toast("FruitBowl Map", string.format("Teleported (%.0f, %.0f)", q.x, q.y))
        end

    -- FruitBowl Shared Light / Dark Theme sync
    elseif cmd == "theme" and type(q.theme) == "string" then
        local th = if q.theme == "light" then "light" else "dark"
        if type(vise.storage) == "table" and type(vise.storage.set) == "function" then
            pcall(vise.storage.set, "fruitbowl_theme", th)
        end
        hud_toast("FruitBowl", "Theme: " .. (if th == "light" then "Light" else "Dark"))

    -- VISE v0.9.8: Live red unread dot on the FruitBowl home tile (`app_dot`)
    elseif cmd == "tile_dot" then
        local on = q.on == true or q.on == 1
        if type(vise.gameui) == "table" and type(vise.gameui.phone) == "table" and type(vise.gameui.phone.app_dot) == "function" then
            pcall(vise.gameui.phone.app_dot, 0x4C415001, on)
        end

    -- VISE v0.9.8: Scripted GPS Route to Blip (`VISE::_START_GPS_ROUTE_TO_BLIP`)
    -- Draws a compass + world distance marker route WITHOUT touching the player's own waypoint.
    elseif cmd == "gps_route" and type(q.x) == "number" and type(q.y) == "number" then
        local tz = if type(q.z) == "number" then q.z else 50.0
        local ok_b, blip = pcall(vise.native.call, "MAP::BLIP_ADD_FOR_COORDS", "u32,v3->i32", 0x1857A152, q.x, q.y, tz)
        if ok_b and type(blip) == "number" and blip ~= 0 then
            pcall(vise.native.call, "VISE::_START_GPS_ROUTE_TO_BLIP", "i32,u32,u32,i32->i32", 2, 0x0490DEB3, 0, blip)
            hud_toast("FruitBowl GPS", string.format("Route set (%.0f, %.0f)", q.x, q.y))
        else
            hud_toast("FruitBowl GPS", "Could not set route blip")
        end

    -- VISE v0.9.8: Real `vise.gameui.phone.message_send(thread, body)` API
    -- Note: tile_dot is strictly reserved for FruitBowl app updates.
    elseif cmd == "sms_alert" and type(q.msg) == "string" then
        local sender = if type(q.sender) == "string" and #q.sender > 0 then q.sender else "FruitBowl"
        if type(vise.gameui) == "table" and type(vise.gameui.phone) == "table" and type(vise.gameui.phone.message_send) == "function" then
            pcall(vise.gameui.phone.message_send, sender, q.msg)
        else
            hud_toast(sender, q.msg)
        end

    -- VISE v0.9.8: Smooth multi-step 2-way SMS dispatch (Ricer & Ammu-Nation)
    elseif cmd == "sms_ricer" and type(q.category) == "string" then
        local cat = string.lower(q.category)
        local reply = if cat == "bike" then "Ricer Bikes: Bati 801, Sanchez, Shinobi. Call Ricer to drop!"
            elseif cat == "boat" then "Ricer Boats: Speeder, Dinghy, Jetmax. Call Ricer to drop!"
            else "Ricer Cars: Coquette, Banshee, Buffalo, Infernus. Call Ricer to drop!"
        if type(vise.gameui) == "table" and type(vise.gameui.phone) == "table" and type(vise.gameui.phone.message_send) == "function" then
            pcall(vise.gameui.phone.message_send, "Ricer", reply)
        else
            hud_toast("Ricer", reply)
        end
    elseif cmd == "sms_ammu" and type(q.choice) == "string" then
        local ch = string.lower(q.choice)
        if ch == "ammo" then
            do_ammu_refill_all()
        elseif ch == "throwables" then
            fb_give_weapon_hash(KEROSENE_EXTRA_WEAPONS.molotov, 10)
            fb_give_weapon_hash(KEROSENE_EXTRA_WEAPONS.sticky_bomb, 10)
        elseif ch == "shocker" then
            fb_give_weapon_hash(KEROSENE_EXTRA_WEAPONS.coil_shocker, 25)
        end
        local msg = "Ammu-Nation: Delivered " .. ch .. " right to your pack."
        if type(vise.gameui) == "table" and type(vise.gameui.phone) == "table" and type(vise.gameui.phone.message_send) == "function" then
            pcall(vise.gameui.phone.message_send, "Ammu-Nation", msg)
        else
            hud_toast("Ammu-Nation", msg)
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

local FRUITBOWL_VERSION = "1.4.0"
local fb_contact_ids: { [string]: number } = {}
local fb_gps_last_ms = 0

local function fb_phone_api(): any
    if type(vise.gameui) == "table" and type(vise.gameui.phone) == "table" then
        return vise.gameui.phone
    end
    return nil
end

local function fb_send_sms(sender: string, body: string)
    local p = fb_phone_api()
    if p and type(p.message_send) == "function" then
        local ok, res, err = pcall(p.message_send, sender, body)
        if type(vise.log) == "function" then
            vise.log(string.format("[FruitBowl] sms '%s' ok=%s res=%s err=%s", sender, tostring(ok), tostring(res), tostring(err)))
        end
    else
        if type(vise.log) == "function" then
            vise.log("[FruitBowl] sms API unavailable; using toast")
        end
        hud_toast(sender, body)
    end
end

-- Check for freshly updated FruitBowl version and notify via real VISE 0.9.8 message_send.
local function fb_notify_if_updated()
    local p = fb_phone_api()
    if type(vise.storage) ~= "table" or type(vise.storage.get) ~= "function" then
        return
    end
    local ok, prev = pcall(vise.storage.get, "fruitbowl_last_version")
    if ok and prev == FRUITBOWL_VERSION then
        return
    end
    pcall(vise.storage.set, "fruitbowl_last_version", FRUITBOWL_VERSION)
    if p and type(p.app_dot) == "function" then
        pcall(p.app_dot, 0x4C415001, false)
    end
    fb_send_sms("FruitBowl", "FruitBowl updated to v1.3.0! New: Live Map, iOS/Android nav, Light/Dark theme, haptics & custom Contacts.")
end

-- VISE v0.9.8: Register FruitBowl, Ricer, Ammu-Nation & vcOS as callable native Contacts
-- with registered custom picture icons (avoids Lucia's default fallback face).
local function fb_register_picture_icon(key: string, rel_path: string): string?
    if type(vise.gameui) == "table" and type(vise.gameui.picture_load) == "function" then
        local ok, pic_key = pcall(vise.gameui.picture_load, rel_path)
        if ok and pic_key ~= nil then
            return pic_key
        end
    end
    return key
end

local function fb_register_contacts_and_sms()
    local p = fb_phone_api()
    if not p or type(p.contact_add) ~= "function" then
        return
    end
    local defs = {
        { key = "fruitbowl", name = "FruitBowl", sub = "App Hub v" .. FRUITBOWL_VERSION, icon = "fruitbowl_icons/fruitbowl_icon.png", choices = { "Toggle Theme", "Check Updates" }, intro = "FruitBowl Hub online. Call us anytime to toggle theme or check updates." },
        { key = "ricer", name = "Ricer", sub = "Vehicle Dispatch", icon = "fruitbowl_icons/ricer_icon.png", choices = { "Drop Car", "Drop Bike", "Drop Boat" }, intro = "Need wheels? Call Ricer and pick Car, Bike, or Boat." },
        { key = "ammu", name = "Ammu-Nation", sub = "Tactical Supply", icon = "fruitbowl_icons/ammu_icon.png", choices = { "Refill Ammo", "Throwables", "Coil Shocker" }, intro = "Locked and loaded. Call Ammu-Nation for instant drops." },
        { key = "vcos", name = "vcOS", sub = "ctOS Link", icon = "fruitbowl_icons/companion_icon.png", choices = { "All Targets", "Peds Only", "Vehicles Only" }, intro = "vcOS ready. Call to switch scanner filter mode." },
    }
    for _, d in ipairs(defs) do
        local pic_key = fb_register_picture_icon("fb_contact_" .. d.key, d.icon)
        local ok, id = pcall(p.contact_add, d.name, d.sub, pic_key, d.choices, true)
        if ok and type(id) == "number" then
            fb_contact_ids[d.key] = id
        end
        if d.intro then
            fb_send_sms(d.name, d.intro)
        end
    end
end

-- Poll callable contact choices & push live player GPS to %LOCALAPPDATA%\larp\player_pos.json.
-- Removed fb_tick_v13 (os.clock() is nil in VISE sandboxed Luau and stopped on_tick!).
-- Pause menu / Contacts / Live Map tick hooks are disabled so FruitBowl's main on_tick runs cleanly.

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
        local white_val: boolean? = nil
        local enemies_val: boolean? = nil
        local police_val: boolean? = nil
        local story_val: boolean? = nil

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
            if type(payload.white) == "boolean" then white_val = payload.white end
            if type(payload.enemies) == "boolean" then enemies_val = payload.enemies end
            if type(payload.police) == "boolean" then police_val = payload.police end
            if type(payload.story) == "boolean" then story_val = payload.story end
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
            if string.find(payload, '"white"%s*:%s*true') ~= nil then white_val = true
            elseif string.find(payload, '"white"%s*:%s*false') ~= nil then white_val = false end
            if string.find(payload, '"enemies"%s*:%s*true') ~= nil then enemies_val = true
            elseif string.find(payload, '"enemies"%s*:%s*false') ~= nil then enemies_val = false end
            if string.find(payload, '"police"%s*:%s*true') ~= nil then police_val = true
            elseif string.find(payload, '"police"%s*:%s*false') ~= nil then police_val = false end
            if string.find(payload, '"story"%s*:%s*true') ~= nil then story_val = true
            elseif string.find(payload, '"story"%s*:%s*false') ~= nil then story_val = false end
        end

        if cmd ~= nil and cmd ~= "" then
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
                white = white_val,
                enemies = enemies_val,
                police = police_val,
                story = story_val,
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
    if fb_panel_open then
        local gp = (vise :: any).gameui and (vise :: any).gameui.phone
        if type(gp) == "table" and type(gp.screen_state) == "function" then
            local st = gp.screen_state()
            if type(st) == "table" and st.home_active ~= true then
                set_fb_phone_overlay(false)
            end
        end
    end
    UI.tick(step_dt)
    if type(vise.gameui) == "table" and vise.gameui.available() then
        if not base_registered then
            retry_timer -= step_dt
            if retry_timer <= 0.0 then
                retry_timer = 3.0
                register_base_tiles()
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

    -- ZeroDay Contracts tick
    ZeroDay.tick(step_dt)
end)

vise.on_unload(function()
    ZeroDay.cleanup()
    active_hop = nil
    wanted_clear_timer = 0.0
    set_fb_phone_overlay(false)

    pcall(function()
        local tc = (vise :: any).timecycle
        if type(tc) == "table" and type(tc.clear) == "function" then tc.clear() end
        local wt = (vise :: any).weapon and (vise :: any).weapon.tuning
        if type(wt) == "table" and type(wt.clear) == "function" then wt.clear() end
        local vd = (vise :: any).vehicle and (vise :: any).vehicle.durability
        if type(vd) == "table" and type(vd.clear_crumple_rules) == "function" then vd.clear_crumple_rules() end
    end)

    if store_home_id ~= nil then
        pcall(function()
            GameUI.phone.remove("app", store_home_id)
        end)
        store_home_id = nil
    end

    ViseHelpers.cleanup()
end)
