-- Offline check for flamingo.luau: a fake VISE API, menu and game, no real game needed.
-- Run from this folder:  lua test_flamingo.lua
local in_tick, tick, unload = false
local keys, down, store, tips = {}, {}, {}, {}
local game = { ped = "ped1", health = 40, wanted = 3, ranks = { [30] = 100, [31] = 100 }, owned = {}, given = {},
    ground = 25, loaded = true, waypoint = true, accept = 1, invincible = {}, frozen = {}, max_wanted = 6,
    burst = {}, fuel = {}, nitro = {}, density = {}, pos = { 10, 20, 30 }, hour = 7, upright = true, heat = {}, blocked = {} }

local function native(fn) return function(...) assert(in_tick, "native call outside the tick") return fn(...) end end

local natives = {
    ["ENTITY::SET_ENTITY_INVINCIBLE"] = function(e, on) game.invincible[e] = on end,
    ["ENTITY::GET_ENTITY_MAX_HEALTH"] = function() return 200 end,
    ["ENTITY::FREEZE_ENTITY_POSITION"] = function(e, on) game.frozen[e] = on end,
    ["ENTITY::HAS_COLLISION_LOADED_AROUND_POSITION"] = function() return game.loaded end,
    ["PLAYER::SET_MAX_WANTED_LEVEL"] = function(n) game.max_wanted = n end,
    ["PLAYER::SET_POLICE_IGNORE_PLAYER"] = function() end,
    ["LAW::_CLEAR_CRIME_RECORD_FOR_PED"] = function(p) game.heat[p .. " record"] = nil end,
    ["LAW::_ABSOLVE_PED_CRIMES"] = function(p, _, who) assert(#who == 16) game.heat[p .. " crimes"] = nil end,
    ["LAW::_ABSOLVE_PED_FROM_WITNESSES"] = function(p) game.heat[p .. " witnesses"] = nil end,
    ["LAW::_ABSOLVE_PED_RECOGNITION"] = function(p, _, who) assert(#who == 16) game.heat[p .. " face"] = nil end,
    ["VEHICLE::SET_VEHICLE_IS_WANTED"] = function(c, on) game.heat[c] = on or nil end,
    ["PAD::DISABLE_CONTROL_ACTION"] = function(pad, control) game.blocked[pad .. ":" .. control] = true end,
    ["ATTRIBUTE::GET_ATTRIBUTE_RANK"] = function(_, a) return game.ranks[a] end,
    ["ATTRIBUTE::SET_ATTRIBUTE_BASE_RANK"] = function(_, a, v) game.ranks[a] = v end,
    ["WEAPON::HAS_PED_GOT_WEAPON"] = function(_, h) return game.owned[h] == true end,
    ["VISE::_GIVE_ITEM_TO_PED"] = function(_, h, count, fit)
        assert(fit == 0, "must never drop or delete a weapon the player has")
        table.insert(game.given, { h, count })
        if game.accept == 1 then game.owned[h] = true end
        return game.accept
    end,
    ["VISE::_ADD_CASH"] = function(_, n) return 500 + n end,
    ["PATH::GET_APPROX_HEIGHT_FOR_POINT"] = function() return 20 end,
    ["STREAMING::SET_FOCUS_POS_AND_VEL"] = function() game.focus = true end,
    ["STREAMING::CLEAR_FOCUS"] = function() game.focus = false end,
    ["STREAMING::REQUEST_COLLISION_AT_COORD"] = function() end,
    ["CLOCK::PAUSE_CLOCK"] = function(on) game.clock_stopped = on end,
    ["VEHICLE::SET_VEHICLE_TYRES_CAN_BURST"] = function(c, on) game.burst[c] = on end,
    ["VEHICLE::SET_VEHICLE_ON_GROUND_PROPERLY"] = function() return game.upright end,
}
local call = native(function(name, _, ...) return assert(natives[name], "unknown native " .. name)(...) end)

local H = { CURRENCY_HASHES = { PATHSET_PLAYER_CURRENCY = 1 } }
for name, fn in pairs({
    player_ped = function() return game.ped end,
    entity_exists = function(e) return e ~= game.gone end,
    current_vehicle = function() return game.vehicle end,
    entity_coords = function() return true, game.pos[1], game.pos[2], game.pos[3] end,
    entity_heading = function() return true, 1.5 end,
    set_entity_health = function(_, v) game.health = v end,
    set_ped_armour_all_zones = function() end,
    get_ped_total_armour = function() return true, 0 end,
    get_wanted_level = function() return true, game.wanted end,
    set_wanted_level = function(_, n) game.wanted = math.min(n, game.max_wanted) end,
    clear_wanted_level = function() game.wanted = 0 end,
    set_infinite_ammo_all = function(_, on) game.ammo = on end,
    set_infinite_ammo_clip = function() end,
    set_infinite_stamina = function(_, on) game.stamina = on end,
    set_seatbelt = function(_, on) game.belt = on end,
    get_inventory_id_from_ped = function() return 1 end,
    set_longarm_carry_limit = function() end,
    credit_bank_account = function(n) return true, n end,
    repair_vehicle = function() return true end,
    set_min_petrol_level_fraction = function(c, v) game.fuel[c] = v end,
    has_nitrous = function(c) return c == "car" end,
    set_nitrous_level = function(c, v) game.nitro[c] = v end,
    get_clock = function() return true, game.hour, 30, 0 end,
    set_clock = function(h) game.hour = h return true end,
    set_weather = function(w) game.weather, game.weather_calls = w, (game.weather_calls or 0) + 1 end,
    set_time_scale = function(v) game.speed = v end,
    set_vehicle_density_this_frame = function(v) game.density.cars = v end,
    set_random_vehicle_density_this_frame = function() end,
    set_parked_vehicle_density_this_frame = function(v) game.density.parked = v end,
    set_ped_density_this_frame = function(v) game.density.people = v end,
    set_scenario_ped_density_this_frame = function() end,
    is_player_switch_in_progress = function() return false end,
    get_waypoint_coords = function() return game.waypoint, 1000, -500, 0 end,
    is_load_scene_active = function() return false end,
    load_scene_start_sphere = function() return true end,
    is_load_scene_loaded = function() return game.loaded end,
    load_scene_stop = function() end,
    teleport_entity = function(e, x, y, z, h) game.moved = { e, x, y, z, h } end,
}) do H[name] = native(fn) end

-- The menu, with the parts of VISE's UI kit the trainer uses: rows are copied when added, as the kit does.
local UI, open_page, menu, answer = {}, nil, nil, true
local List = {}
List.__index = List
function List:get(id) for _, r in ipairs(self.rows) do if r.id == id then return r end end end
function List:current() return self.rows[self.selected] end
function List:set_value(id, v)
    local r = assert(self:get(id), "no row " .. id)
    if r.kind == "slider" then v = math.max(r.min, math.min(r.max, v)) end
    r.value = v
end
local function row(kind, label, o, more)
    local r = {}
    for k, v in pairs(o or {}) do r[k] = v end
    for k, v in pairs(more) do r[k] = v end
    r.kind, r.label = kind, label
    return r
end
function UI.action(l, fn, o) return row("action", l, o, { on_select = fn }) end
function UI.toggle(l, v, fn, o) return row("toggle", l, o, { value = v, on_change = fn }) end
function UI.slider(l, o, fn) return row("slider", l, o, { on_change = fn }) end
function UI.choice(l, options, i, fn, o) return row("choice", l, o, { options = options, index = i, on_change = fn }) end
function UI.submenu(l, m, o) return row("submenu", l, o, { menu = m }) end
function UI.header(l) return row("header", l, nil, {}) end
function UI.page(o)
    local p = { title = o.title, tabs = {}, on_open = o.on_open, on_key = o.on_key, tab = 1 }
    function p:add_tab(t)
        local rows = {}
        for i, r in ipairs(t.rows) do rows[i] = row(r.kind, r.label, r, {}) end
        local list = setmetatable({ rows = rows, selected = 1 }, List)
        table.insert(self.tabs, { name = t.name, list = list })
        return list
    end
    function p:list() return self.tabs[self.tab].list end
    return p
end
function UI.close_all() open_page = nil end
function UI.confirm(_, _, fn) game.asked = true fn(answer) end
function UI.open_with(p, o) menu = p assert(o.key == "F12") end
function UI.notify(t) table.insert(tips, t) end
function UI.tick() assert(in_tick) end
function UI.busy() return open_page ~= nil end

package.preload.vise_helpers = function() return H end
package.preload.ui_kit = function() return UI end
package.preload.world_nav = function()
    return { resolve_ground_z = native(function(_, _, _, fallback)
        if game.ground then return game.ground, true end
        return fallback, false
    end) }
end

vise = {
    log = function() end,
    native = { call = call, available = function() return true end },
    input = {
        just_pressed = function(k) local hit = keys[k] keys[k] = nil return hit == true end,
        is_down = function(k) return down[k] == true end,
        pad_is_down = function(k) return down["pad " .. k] == true end,
    },
    storage = { get = function(k) return store[k] end, set = function(k, v) store[k] = v end },
    on_tick = function(f) tick = f end,
    on_unload = function(f) unload = f end,
}

assert(loadfile("flamingo.luau"))()

local function inside(fn, ...) in_tick = true local a = fn(...) in_tick = false return a end
local function run(seconds) for _ = 1, math.ceil(seconds * 30) do inside(tick, 1 / 30) end end
local function open(p) open_page = p or menu if open_page.on_open then inside(open_page.on_open, open_page) end end
local function find(label, p)
    for t, tab in ipairs((p or menu).tabs) do
        for i, r in ipairs(tab.list.rows) do if r.label == label then return r, tab.list, t, i end end
    end
    error("no row " .. label)
end
local function press(label, p)
    local r, list = find(label, p)
    inside(function() r.on_select(list, r) end)
    run(0.1)
    return r.badge
end
local function set(label, v)
    local r, list = find(label)
    assert(not r.disabled, label .. " is disabled")
    if r.kind == "choice" then
        for i, o in ipairs(r.options) do if o == v then r.index = i end end
        assert(r.options[r.index] == v, "no option " .. v)
        inside(function() r.on_change(v, r.index, list, r) end)
    else
        r.value = v
        inside(function() r.on_change(v, list, r) end)
    end
    run(0.1)
end
local function heat_up(...)
    game.heat = {}
    for _, what in ipairs({ ... }) do game.heat[what] = true end
end
local function key(k, seconds) keys[k] = true run(seconds or 0.1) end

-- Nothing in the game yet: the menu opens and says so
game.ped = nil
open() run(0.1)
assert(press("Heal"):find("Not in the game"))
game.ped = "ped1" run(0.1)

-- Every row explains itself, and ids are used once
for _, tab in ipairs(menu.tabs) do
    local seen = {}
    for _, r in ipairs(tab.list.rows) do
        assert(r.kind == "header" or r.desc or r.detail, "no description: " .. r.label)
        assert(not r.id or not seen[r.id]) seen[r.id or 0] = r.id
    end
end

-- Player
open()
assert(find("Maximum Health").value == 100 and find("Wanted Level").value == 3 and find("Time of Day").value == 7)
assert(press("Heal") == "Healed" and game.health == 200)
assert(press("Fill Armour"):find("vest"))
set("Maximum Health", 110) assert(game.ranks[30] == 110)
game.ranks[31] = 0
open() assert(find("Maximum Stamina").disabled, "an unexpected rank switches the slider off")
local r, list = find("Maximum Stamina")
inside(function() r.on_change(200, list, r) end) assert(game.ranks[31] == 0, "must not write over an unexpected rank")
assert(press("Wallet + $10,000") == "$10500 now")
open() assert(find("Heal").badge == nil, "old answers go when the menu opens again")
set("God Mode", true) assert(game.invincible.ped1)
game.ped = "ped2" run(0.1)
assert(game.invincible.ped2 and not game.invincible.ped1, "god mode must follow the character switch")
set("God Mode", false) assert(game.invincible.ped2 == false)
run(1) assert(game.invincible.ped2 == false)

-- Police
set("Wanted Level", 4) assert(game.wanted == 4)
set("Never Wanted", true) assert(game.max_wanted == 0 and game.wanted == 0)
set("Wanted Level", 2) assert(game.max_wanted == 6 and game.wanted == 2, "asking for stars must lift never wanted")
assert(find("Never Wanted").value == false) run(1) assert(game.wanted == 2)
key("F3") assert(game.wanted == 0 and tips[#tips]:find("cleared"))
-- The heat goes with the stars, on every way to clear them
local ways = {
    f3 = function() key("F3") end,
    row = function() press("Clear Wanted Level") end,
    slider = function() set("Wanted Level", 0) end,
    never = function() set("Never Wanted", true) end,
}
game.vehicle = "car"
for name, clear in pairs(ways) do
    game.wanted = 3
    heat_up("ped2 record", "ped2 crimes", "ped2 witnesses", "ped2 face", "car")
    clear()
    assert(game.wanted == 0 and next(game.heat) == nil, name .. " leaves heat: " .. tostring(next(game.heat)))
end
set("Never Wanted", false)
game.vehicle = nil run(1)
heat_up("ped2 face") key("F3") assert(next(game.heat) == nil, "on foot too")

-- Weapons
inside(function() local g, l = find("Give All Guns") g.on_select(l, g) end) run(0.1)
assert(find("Give All Guns").badge:find("left"))
run(20)
local guns = #game.given
assert(guns == 57 and find("Give All Guns").badge == "Done", guns)
press("Give All Guns") run(20) assert(#game.given == guns, "weapons already owned must be skipped")
local pistols, melee = find("Pistols").menu, find("Melee").menu
open(pistols) assert(find("Pistol", pistols).badge == "Owned")
game.accept = 0
assert(press("Machete", melee) == "Refused")
game.accept = 1
press("Give All of These", melee) press("Give All of These", melee) run(5)
assert(find("Give All of These", melee).badge == "Stopped" and #game.given < guns + 10, "a second press stops it")
press("Machete", melee) assert(find("Machete", melee).badge == "Owned")
local thrown = find("Thrown").menu
press("Molotov", thrown) press("Molotov", thrown) assert(#game.given >= guns + 3, "thrown weapons can be topped up")

-- Vehicle
assert(press("Repair and Clean"):find("vehicle first") and press("Turn Upright"):find("vehicle first"))
set("Indestructible", true) set("Endless Fuel", true) set("Endless Nitrous", true) set("Seatbelt", true)
assert(game.belt == true)
game.vehicle = "car" run(1)
assert(game.invincible.car and game.burst.car == false and game.fuel.car == 1 and game.nitro.car == 1)
assert(press("Repair and Clean") == "Like new" and press("Turn Upright") == "Upright")
game.vehicle = "bike" run(1)
assert(game.invincible.car == false and game.burst.car == true and game.fuel.car == 0, "the car left behind is normal again")
assert(game.invincible.bike and game.nitro.bike == nil, "no nitrous for one without it")
game.vehicle, game.gone = nil, "bike" run(1)
assert(game.invincible.bike == true, "a car that is gone must not be touched")
game.gone = nil
set("Indestructible", false) set("Endless Fuel", false) set("Endless Nitrous", false)

-- World
set("Time of Day", 22) assert(game.hour == 22)
set("Stop the Clock", true) assert(game.clock_stopped == true)
set("Stop the Clock", false) assert(game.clock_stopped == false)
set("Weather", "Rain") set("Weather", "Hurricane") set("Weather", "Fog") run(1)
assert(game.weather == "foggy" and game.weather_calls == 1, "only the one you stop on")
set("Weather", "Automatic") run(1) assert(game.weather == nil and game.weather_calls == 2)

-- The menu holds the game, and Escape or Start closes it without the pause menu
local function pause_blocked()
    game.blocked = {} run(1 / 30)
    return game.blocked["0:" .. 0xD82E0BD2] and game.blocked["2:" .. 0xD82E0BD2] and game.blocked["2:" .. 0x4A903C11]
end
UI.close_all() run(1) assert(game.speed == 1 and not pause_blocked(), "nothing is held without the menu")
for _, k in ipairs({ "ESCAPE", "pad START" }) do
    open() run(0.1) assert(game.speed == 0.01 and pause_blocked())
    down[k] = true run(0.1) assert(open_page == nil and game.speed == 1, k .. " closes the menu")
    run(3) assert(pause_blocked(), "still blocked while it is held")
    down[k] = nil run(0.1) assert(pause_blocked()) run(1) assert(not pause_blocked())
    down[k] = true run(0.1) assert(not pause_blocked(), "without the menu it is the game's key") down[k] = nil
end
open() run(0.1)
set("Game Speed", "50%") assert(game.speed == 0.01, "the choice waits for the menu to close")
UI.close_all() run(0.1) assert(game.speed == 0.5)
open() run(0.1) game.ped = nil run(0.1) assert(game.speed == 0.5, "never holds a game that is loading")
game.ped = "ped2" run(0.1) assert(game.speed == 0.01)
UI.close_all() run(1)
assert(game.density.cars == nil, "normal traffic is left alone")
set("Traffic", "None") set("People", "Half")
assert(game.density.cars == 0 and game.density.parked == 0 and game.density.people == 0.5)

-- Teleport
assert(press("Back Again"):find("No teleport"))
open()
key("F1", 1)
assert(game.moved[1] == "ped2" and game.moved[4] == 26 and not game.frozen.ped2 and not game.focus)
assert(open_page == nil, "the menu closes")
game.pos = { 1000, -500, 26 }
press("Back Again") run(1)
assert(game.moved[2] == 10 and game.moved[4] == 30.3 and game.moved[5] == 1.5, "back where it started")
game.moved, game.vehicle, game.ground = nil, "car", -40
key("F1", 1) assert(game.moved[1] == "car" and game.moved[4] == 1, "water: land on the surface")
game.moved, game.ground, game.loaded = nil, nil, false
key("F1", 5) assert(game.frozen.car and not game.moved, "wait for the map")
run(10) assert(not game.frozen.car and not game.moved and not game.focus, "no ground: stay put, unfrozen")
game.waypoint = false
key("F1") assert(tips[#tips]:find("waypoint") and not game.frozen.car)
assert(press("To the Waypoint"):find("waypoint"))

-- Saved places
game.pos, game.loaded, game.vehicle = { 100, 200, 7 }, true, nil
open()
local slot = find("Place 1") assert(slot.badge == "Empty")
press("Place 1") assert(slot.badge == "Saved" and store.place1 == "100.00 200.00 7.00 1.5000", store.place1)
open() assert(slot.badge == "Here")
game.pos = { 100, 3200, 7 }
open() assert(slot.badge == "3.0 km south", slot.badge)
game.pos = { -200, 0, 7 } open() assert(slot.badge == "361 m north-east", slot.badge)
game.pos = { 900, 250, 7 } open() assert(slot.badge == "802 m west", slot.badge)
game.pos = { 100, 3200, 7 }
game.moved = nil
press("Place 1") run(1)
assert(game.moved[2] == 100 and game.moved[3] == 200 and game.moved[4] == 7.3, "a pier needs no ground below it")
local function place_key(action) inside(function() menu.on_key(menu, action, slot) end) end
answer = false place_key("extra") assert(game.asked and store.place1:find("^100.00 200.00"), "no means no")
answer = true place_key("extra") assert(store.place1:find("^100.00 3200.00"))
place_key("alt") assert(store.place1 == "" and slot.badge == "Empty")
game.asked = false place_key("alt") assert(not game.asked, "nothing to empty")
store.place2 = "nonsense" open() assert(find("Place 2").badge == "Empty")
inside(function() menu.on_key(menu, "extra", find("Heal")) end)
menu.tab = 5
menu:list().selected = 4 run(0.1) assert(menu.extra_hints, "places show their two keys")
menu.tab = 1 run(0.1) assert(not menu.extra_hints)

-- Reload in the middle of a teleport leaves nothing stuck
game.waypoint, game.loaded, game.vehicle = true, false, "car"
set("God Mode", true) set("Indestructible", true) set("Stop the Clock", true)
key("F1", 1) assert(game.frozen.car)
inside(unload, "reload")
assert(not game.frozen.car and not game.focus and not game.invincible.ped2 and not game.invincible.car and not game.clock_stopped)
assert(game.belt == false)
print("flamingo: all checks passed (" .. guns .. " guns)")
