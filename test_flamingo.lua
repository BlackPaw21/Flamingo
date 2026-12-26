-- Offline check for flamingo.luau: a fake VISE API, menu and game, no real game needed.
-- Run from this folder:  lua test_flamingo.lua
local in_tick, tick, unload = false
local keys, down, store, tips = {}, {}, {}, {}
local game = { wallet = 500, multiplayer = false, shared = 0, ped = "ped1", health = 40, wanted = 3, owned = {}, given = {},
    ground = 25, loaded = true, waypoint = true, accept = 1, invincible = {}, no_arrest = {}, drain = {}, frozen = {}, max_wanted = 6,
    blind = {}, cars = {}, parts = {}, kept = {}, owned_car = {}, burst = {}, fuel = {}, nitro = {}, density = {}, pos = { 10, 20, 30 }, hour = 7, upright = true, heat = {}, blocked = {}, pictures = {} }

local function native(fn) return function(...) assert(in_tick, "native call outside the tick") return fn(...) end end

local natives = {
    ["NETWORK::_CAN_ACCESS_MULTIPLAYER"] = function() return game.multiplayer end,
    ["NETWORK::NETWORK_GET_ENTITY_IS_NETWORKED"] = function(p) assert(p == game.ped) return game.shared end,
    ["ENTITY::SET_ENTITY_INVINCIBLE"] = function(e, on) game.invincible[e] = on end,
    ["ENTITY::GET_ENTITY_MAX_HEALTH"] = function() return 200 end,
    ["ENTITY::FREEZE_ENTITY_POSITION"] = function(e, on) game.frozen[e] = on end,
    ["ENTITY::HAS_COLLISION_LOADED_AROUND_POSITION"] = function() return game.loaded end,
    ["PLAYER::SET_MAX_WANTED_LEVEL"] = function(n) game.max_wanted = n end,
    ["LAW::_SET_CAN_LAW_ARREST_PED"] = function(p, on) game.no_arrest[p] = not on or nil end,
    ["PLAYER::_SET_PLAYER_SPECIAL_ABILITY_PARAMS"] = function(p, slot, f)
        assert(f[0] < 0 and f[8] < 0 and f[4] > 0, "only the drain changes, and the game takes 0 for 1")
        game.drain[p .. slot] = f[4]
    end,
    ["PLAYER::SET_POLICE_IGNORE_PLAYER"] = function(p, on) game.blind[p .. " police"] = on or nil end,
    ["PLAYER::SET_EVERYONE_IGNORE_PLAYER"] = function(p, on) game.blind[p .. " people"] = on or nil end,
    ["LAW::_SET_ALL_PEDS_IGNORE_PED_CRIMES"] = function(p, on) game.blind[p .. " crimes"] = on or nil end,
    ["LAW::_SUPPRESS_WITNESSES_FOR_PED"] = function(p, on) game.blind[p .. " witnesses"] = on or nil end,
    ["EVENT::SUPPRESS_SHOCKING_EVENTS_NEXT_FRAME"] = function() game.calm = (game.calm or 0) + 1 end,
    ["EVENT::SUPPRESS_AGITATION_EVENTS_NEXT_FRAME"] = function() end,
    ["PED::SET_BLOCKING_OF_NON_TEMPORARY_EVENTS_FOR_AMBIENT_PEDS_THIS_FRAME"] = function(on) assert(on == true) end,
    ["VISE::_GAME_IMAGE_BASE"] = function() return "0x0000000140000000" end,
    ["MISC::GET_LINE_PLANE_INTERSECTION"] = function(...)
        local a = { ... }
        assert(a[13] == 0x140000000 + 0xAB778B0, "only ever this one value")
        -- The game's own sum: from, to, a point of the plane, its normal. It writes nothing when the line runs along the plane.
        local function dot(i) return a[i] * a[10] + a[i + 1] * a[11] + a[i + 2] * a[12] end
        local fall = dot(4) - dot(1)
        if fall == 0 then return false end
        game.highest = (dot(7) - dot(1)) / fall ~= 0
        game.pokes = (game.pokes or 0) + 1
        return true
    end,
    ["MISC::SET_TIME_SCALE"] = function(v) game.speed = game.highest and math.max(v, 1) or math.min(v, 1) end,
    ["LAW::_CLEAR_CRIME_RECORD_FOR_PED"] = function(p) game.heat[p .. " record"] = nil end,
    ["LAW::_ABSOLVE_PED_CRIMES"] = function(p, _, who) assert(#who == 16) game.heat[p .. " crimes"] = nil end,
    ["LAW::_ABSOLVE_PED_FROM_WITNESSES"] = function(p) game.heat[p .. " witnesses"] = nil end,
    ["LAW::_ABSOLVE_PED_RECOGNITION"] = function(p, _, who) assert(#who == 16) game.heat[p .. " face"] = nil end,
    ["VEHICLE::SET_VEHICLE_IS_WANTED"] = function(c, on) game.heat[c] = on or nil end,
    ["PAD::DISABLE_CONTROL_ACTION"] = function(pad, control) game.blocked[pad .. ":" .. control] = true end,
    ["WEAPON::HAS_PED_GOT_WEAPON"] = function(_, h) return game.owned[h] == true end,
    ["WEAPON::_IS_WEAPON_A_SHORTARM"] = function(h) return h == 0x7F0243FE end,
    ["VISE::_GIVE_ITEM_TO_PED"] = function(_, h, count, fit)
        assert(fit == 0, "must never drop or delete a weapon the player has")
        table.insert(game.given, { h, count })
        if game.accept == 1 and h ~= game.no_room then game.owned[h] = true end
        return game.accept
    end,
    ["VISE::_ADD_CASH"] = function(_, n) if game.wallet >= 0 then game.wallet = game.wallet + n end return game.wallet end,
    ["PATH::GET_APPROX_HEIGHT_FOR_POINT"] = function() return 20 end,
    ["STREAMING::SET_FOCUS_POS_AND_VEL"] = function() game.focus = true end,
    ["STREAMING::CLEAR_FOCUS"] = function() game.focus = false end,
    ["STREAMING::REQUEST_COLLISION_AT_COORD"] = function() end,
    ["CLOCK::PAUSE_CLOCK"] = function(on) game.clock_stopped = on end,
    ["VEHICLE::SET_VEHICLE_TYRES_CAN_BURST"] = function(c, on) game.burst[c] = on end,
    ["VEHICLE::SET_VEHICLE_WHEELS_CAN_BREAK"] = function(c, on) game.burst[c .. " wheels"] = on end,
    ["VEHICLE::SET_VEHICLE_CAN_BREAK"] = function(c, on) game.burst[c .. " parts"] = on end,
    ["VEHICLE::SET_VEHICLE_CAN_BE_VISIBLY_DAMAGED"] = function(c, on) game.burst[c .. " dents"] = on end,
    ["ENTITY::GET_ENTITY_MODEL"] = function(c) return game.cars[c] end,
    ["ENTITY::IS_ENTITY_DEAD"] = function(c) return game.wreck == c end,
    ["ENTITY::IS_ENTITY_A_MISSION_ENTITY"] = function(c) return game.mission == c or game.kept[c] == true end,
    ["ENTITY::SET_ENTITY_AS_MISSION_ENTITY"] = function(c) game.kept[c] = true end,
    ["ENTITY::SET_ENTITY_AS_NO_LONGER_NEEDED"] = function(b) game.kept[b.bytes] = nil end,
    ["VEHICLE::SET_VEHICLE_HAS_BEEN_OWNED_BY_PLAYER"] = function(c, on) game.owned_car[c] = on end,
    ["VEHICLE::SET_VEHICLE_IS_STOLEN"] = function(_, on) assert(on == false) end,
    ["VEHICLE::_SET_VEHICLE_NEEDS_KEYS"] = function(_, on) assert(on == false) end,
    ["VEHICLE::_GET_CURRENT_MOD_ITEM_IN_SLOT_ON_VEHICLE"] = function(c, slot)
        assert(slot == 0x8C570222)
        return (game.parts[c] or {})[77] and 77 or 0
    end,
    -- The game's list: how many at 0x08, how big one is at 0x10, the first at 0x28
    ["VEHICLE::_GET_MOD_ITEMS_ON_VEHICLE"] = function(c, out)
        assert(out[0] == nil, "the game takes a used one for a list of its own")
        local list, n = { [0x10] = 8 }, 0
        for item in pairs(game.parts[c] or {}) do list[0x28 + n * 8], n = item, n + 1 end
        list[0x08] = n
        game.list = list
        out[0], out[4] = 0x5000, 0x2
    end,
    ["VEHICLE::_ADD_MOD_ITEM_TO_VEHICLE"] = function(c, item)
        if game.shy == item then game.shy = nil else game.parts[c][item] = true end
    end,
    ["VEHICLE::_REMOVE_MOD_ITEM_FROM_VEHICLE"] = function(c, item) game.parts[c][item] = nil end,
    ["VEHICLE::GET_CLOSEST_VEHICLE"] = function(x, y, _, _, model, flags)
        local near = game.near
        return near and flags == (near.flags or 71) and near.model == model and math.abs(near.x - x) + math.abs(near.y - y) < 5
            and near.car or string.rep("\0", 16)
    end,
    ["STREAMING::REQUEST_MODEL"] = function(m) game.asked_model = m end,
    ["STREAMING::HAS_MODEL_LOADED"] = function() return game.loaded end,
    ["STREAMING::SET_MODEL_AS_NO_LONGER_NEEDED"] = function(m) assert(m == game.asked_model) game.asked_model = nil end,
    ["VISE::_CREATE_VEHICLE"] = function(model, x, y, z, heading)
        assert(game.loaded, "the model must be loaded first")
        table.insert(game.made, { model, x, y, z, heading })
        local answer = table.remove(game.answers, 1) or 1
        if answer == 1 and game.comes then
            local car = "new" .. #game.made
            game.cars[car], game.parts[car] = model, { [77] = true, [0x3333] = true, [0x1111] = true }
            game.near = { car = car, model = model, x = x, y = y, flags = game.kind }
        end
        return answer
    end,
    ["VEHICLE::SET_VEHICLE_ON_GROUND_PROPERLY"] = function() return game.upright end,
    ["GRAPHICS::_DRAW_SPRITE_WITH_UV"] = function(...) game.drawn = { ... } end,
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
    set_vehicle_doors_locked = function(_, status) assert(status == 1) end,
    set_min_petrol_level_fraction = function(c, v) game.fuel[c] = v end,
    has_nitrous = function(c) return c == "car" end,
    set_nitrous_level = function(c, v) game.nitro[c] = v end,
    get_clock = function() return true, game.hour, 30, 0 end,
    set_clock = function(h) game.hour = h return true end,
    set_weather = function(w) game.weather, game.weather_calls = w, (game.weather_calls or 0) + 1 end,
    set_time_scale = function(v) game.speed = game.highest and 1 or math.min(v, 1) end,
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
    cleanup = function() game.cleaned = true end,
    teleport_entity = function(e, x, y, z, h) game.moved = { e, x, y, z, h } end,
}) do H[name] = native(fn) end

-- The menu, with the parts of VISE's UI kit the trainer uses: rows are copied when added, as the kit does.
local UI, open_page, menu, menu_key, answer = {}, nil, nil, nil, true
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
    menu = menu or p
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
function UI.open_with(fn, o) menu_key = fn assert(o.key == "F12") end
function UI.toggle_open(p) if open_page then open_page = nil else open_page = p end end
function UI.notify(t) table.insert(tips, t) end
function UI.tick() assert(in_tick) end
function UI.busy() return open_page ~= nil end

package.preload.vise_helpers = function() return H end
package.preload.ui_kit = function() return UI end
local pieces, consumed = 0, {}
local Draw = {
    state = { alpha = 1, skipped = false },
    width = function() return 1920 end,
    rect = function() pieces = pieces + 1 end,
    shape = function() pieces = pieces + 1 end,
    round_rect = function() pieces = pieces + 7 end,
}
local Input = { poll = function() consumed = {} end, consume = function(a) consumed[a] = true end }
local COLORS = { tab_edge = {}, list_line2 = {} }
package.preload.ui_kit_draw = function() return Draw end
package.preload.ui_kit_input = function() return Input end
local Parts = { page_detail = function() pieces = pieces + 1 end }
package.preload.ui_kit_parts = function() return Parts end
package.preload.ui_kit_look = function() return { colors = COLORS } end
package.preload.world_nav = function()
    return { resolve_ground_z = native(function(_, _, _, fallback)
        if game.ground then return game.ground, true end
        return fallback, false
    end) }
end

buffer = {    -- Luau has it, plain Lua does not
    create = function() return {} end,
    fromstring = function(s) return { bytes = s } end,
    tostring = function(b) return b.bytes end,
    readu32 = function(b, at) return b[at] or 0 end,
    writef32 = function(b, at, v) b[at] = v end,
}
vise = {
    log = function() end,
    native = { call = call, available = function() return true end },
    input = {
        just_pressed = function(k) local hit = keys[k] keys[k] = nil return hit == true end,
        is_down = function(k) return down[k] == true end,
        pad_is_down = function(k) return down["pad " .. k] == true end,
    },
    memory = { read = function(at, size)
        assert(size >= 1 and size <= 4096)
        if at == 0x143E957CA then return { bytes = game.build or "\x83\x3D\xDF\x20\xCE\x06\x00" } end
        if at == 0x200005000 then return game.list end
        assert(at == 0x200005028, "a wrong address")
        local part = {}
        for k, v in pairs(game.list) do part[k - 0x28] = v end
        return part
    end },
    gameui = {
        texture_set = native(function(k)
            assert(k:find("^0x%x+$") and #k == 18, "a picture's key")
            if game.no_picture then return nil, "not_found" end
            game.pictures[k] = true
            return game.loaded
        end),
        texture_set_release = native(function(k) local had = game.pictures[k] game.pictures[k] = nil return had == true end),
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

-- Q is also RB and E is also D-pad right: only the tab may change, also a moment after the key is up
Input.poll(0.03) assert(not next(consumed))
down.Q = true Input.poll(0.03) assert(consumed.tab_right and not consumed.right)
down.Q = nil Input.poll(0.03) assert(consumed.tab_right, "the pad press can outlast the key")
for _ = 1, 12 do Input.poll(0.03) end assert(not consumed.tab_right)
down.E = true Input.poll(0.03) assert(consumed.right and not consumed.tab_right)
down.E = nil down.RIGHT = true Input.poll(0.03) assert(not consumed.right, "the real key right after it must count")
down.RIGHT = nil for _ = 1, 12 do Input.poll(0.03) end assert(not next(consumed))
down.SPACE = true Input.poll(0.03) assert(consumed.accept and not consumed.alt, "Space must not choose the row too")
down.SPACE = nil down.RETURN = true Input.poll(0.03) assert(not consumed.accept, "Enter right after Space must count")
down.RETURN = nil for _ = 1, 12 do Input.poll(0.03) end assert(not next(consumed))

-- The kit draws 360 sprites a frame, a letter is one, and then the text just ends. A switch costs 3 for a pill, not 7.
Draw.round_rect(0, 0, 62, 28, 14) assert(pieces == 3)
Draw.round_rect(0, 0, 62, 28, 4) assert(pieces == 10, "only full pills are drawn the short way")
pieces = 0 Draw.rect(0, 0, 1, 1, COLORS.tab_edge) Draw.rect(0, 0, 1, 1, COLORS.list_line2) assert(pieces == 0)
Draw.rect(0, 0, 1, 1, {}) assert(pieces == 1)
do
    local function letters(t) return #(t or ""):gsub("[%s*]", "") end
    local BADGE = 18                                -- the longest answer: "Get in a vehicle first"
    -- Measured in the game: the frame round the list, and what a row's value needs
    local FRAME, SUB_FRAME = 119, 44
    local over = {}
    local COST = { toggle = 17, slider = 7, choice = 12, action = 0, submenu = 0, header = -1 }
    local SHORT = { Pistols = true, Revolvers = true, SMGs = true }
    local function check(p, frame)
        for _, tab in ipairs(p.tabs) do
            local rows = tab.list.rows
            local weapon = SHORT[p.title] and letters("Two handguns at most") or letters("Refused")
            for i, r in ipairs(rows) do
                if r.menu then check(r.menu, SUB_FRAME + 2 * letters(r.menu.title)) end
                if r.kind ~= "header" then
                    -- The menu ends bold text only before a space.
                    local text = r.detail and r.detail.body or r.desc or ""
                    assert(not text:find("%w%*%*[^%s]"), "stars would show: " .. r.label)
                    local need = frame + letters(r.label) + letters(r.detail and r.detail.body or r.desc)
                    if r.detail and r.detail.picture then need = need + 1 end
                    if r.place then need = need + 58 elseif not (r.detail or r.weapon) then need = need + (p == menu and BADGE or letters("Stopped")) end
                    local most = 0                  -- of all parts of the list that show this row
                    for from = 1, i do
                        local sum, high, n = 0, 0, from
                        while rows[n] do
                            high = high + (rows[n].kind == "header" and 1.4 or 1)
                            if high > 10.3 then break end
                            sum = sum + letters(rows[n].label) + COST[rows[n].kind] + 1 + (rows[n].place and 6 or 0)
                                + (rows[n].weapon and weapon or 0)
                            n = n + 1
                        end
                        if n > i then most = math.max(most, sum) end
                    end
                    if need + most > 360 then table.insert(over, p.title .. " / " .. r.label .. " " .. need + most) end
                end
            end
        end
    end
    check(menu, FRAME)
    assert(#over == 0, "their text would be cut: " .. table.concat(over, ", "))
end

-- The picture of a weapon: only the one on show is kept, and none once the menu is closed
do
    local with, without, keys = {}, {}, {}
    for _, r in ipairs(menu.tabs[2].list.rows) do
        for _, w in ipairs(r.menu and r.menu:list().rows or {}) do
            if w.weapon then table.insert(w.detail.picture and with or without, w) end
        end
    end
    assert(#with == 113 and #without == 4)
    local function show(r) game.drawn = nil inside(Parts.page_detail, r.detail, 1170) return game.drawn end
    local function held() local n = 0 for _ in pairs(game.pictures) do n = n + 1 end return n end
    open()
    for _, r in ipairs(with) do
        local d = assert(show(r), "no picture: " .. r.label)
        local w, h = d[5] * 1920, d[6] * 1080
        assert(d[1] == r.detail.picture and d[2] == d[1] and held() == 1 and game.pictures[d[1]])
        assert(h == 320 and (w == 320 or w == 640) and math.abs(d[3] * 1920 - w / 2 - 1170) < 0.01 and d[11] == 255)
        keys[d[1]] = true
    end
    assert(not show(without[1]) and held() == 0, "leaving a row gives its picture back")
    game.loaded = false assert(not show(with[1]), "nothing is drawn while the game loads it")
    game.loaded = true assert(show(with[1]))
    Draw.state.skipped = true assert(not show(with[1]) and held() == 1) Draw.state.skipped = false
    game.no_picture = true assert(not show(with[2])) game.no_picture = nil
    show(with[1]) run(0.1) assert(held() == 1)
    open_page = nil run(0.1) assert(held() == 0, "closing the menu gives it back")
end

-- Player
open()
assert(find("Wanted Level").value == 3 and find("Time of Day").value == 7)
assert(press("Heal") == "Healed" and game.health == 200)
assert(press("Fill Armour"):find("vest"))
assert(press("Wallet + $10,000") == "$10500 now")
assert(press("Wallet + $10,000") == "$20000 now", "stops at the game's limit")
assert(press("Wallet + $10,000") == "The wallet is full" and game.wallet == 20000)
game.wallet = 508554
assert(press("Wallet + $10,000") == "The wallet is full" and game.wallet == 508554, "takes nothing away by itself")
assert(press("Set Wallet to $20,000") == "$20000 now" and game.wallet == 20000, "repairs a wallet that is too full")
game.wallet = 0
assert(press("Set Wallet to $20,000") == "$20000 now")
game.wallet = -1
assert(press("Wallet + $10,000") == "Not ready" and press("Set Wallet to $20,000") == "Not ready" and game.wallet == -1)
open() assert(find("Heal").badge == nil, "old answers go when the menu opens again")
assert(press("Heal") == "Healed" and press("Fill Armour") and find("Heal").badge == nil, "only the newest answer stays")
set("God Mode", true) set("Infinite Focus", true) assert(game.invincible.ped1 and game.no_arrest.ped1 and game.drain.ped11 < 0.001)
game.ped = "ped2" run(0.1)
assert(game.invincible.ped2 and not game.invincible.ped1, "god mode must follow the character switch")
assert(game.no_arrest.ped2 and not game.no_arrest.ped1 and game.drain.ped21 < 0.001 and game.drain.ped11 == 1, "so do arrest and focus")
set("Infinite Focus", false) assert(game.drain.ped20 == 1 and game.drain.ped21 == 1, "focus runs out again")
set("God Mode", false) assert(game.invincible.ped2 == false and not game.no_arrest.ped2)
set("Sneaky", true)
for _, who in ipairs({ "people", "police", "crimes", "witnesses" }) do assert(game.blind["ped2 " .. who], who) end
local calm = game.calm run(1) assert(game.calm == calm + 30, "every frame")
game.ped = "ped1" run(0.1) assert(game.blind["ped1 people"] and not game.blind["ped2 people"], "follows the character switch")
set("Never Wanted", true) set("Never Wanted", false) run(1) assert(game.blind["ped1 police"], "the police stay blind while you sneak")
set("Sneaky", false) game.ped = "ped2" run(1) calm = game.calm run(1)
assert(next(game.blind) == nil and game.calm == calm, "everybody sees you again")
run(1) assert(game.invincible.ped2 == false)

-- Police
set("Wanted Level", 4) assert(game.wanted == 4)
set("Never Wanted", true) assert(game.max_wanted == 0 and game.wanted == 0 and find("Wanted Level").value == 0, "the slider follows")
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
-- Late reports count for nothing for a minute, then the police work again
run(1) assert(game.max_wanted == 0 and game.blind["ped2 police"] and game.blind["ped2 witnesses"] and game.blind["ped2 crimes"])
heat_up("ped2 crimes") game.wanted = 2 run(1) assert(game.wanted == 0 and next(game.heat) == nil, "a late report is cleared")
set("Never Wanted", true) set("Never Wanted", false) run(1) assert(game.max_wanted == 0, "the calm outlasts another switch")
run(70) assert(game.max_wanted == 0, "the menu does not use it up")
UI.close_all() run(58) assert(game.max_wanted == 0) run(4) assert(game.max_wanted == 6 and next(game.blind) == nil, "the calm ends")
key("F3") set("Wanted Level", 3) run(1) assert(game.wanted == 3 and game.max_wanted == 6 and next(game.blind) == nil, "asking for stars ends the calm")
set("Never Wanted", true) UI.close_all() key("F3") run(65) assert(game.max_wanted == 0 and game.blind["ped2 police"], "never wanted outlasts the calm")
set("Never Wanted", false)

-- Weapons
inside(function() local g, l = find("Give All Guns") g.on_select(l, g) end) run(0.1)
assert(find("Give All Guns").badge:find("left"))
run(20)
local guns = #game.given
assert(guns == 57 and find("Give All Guns").badge == "Done", guns)
press("Give All Guns") run(20) assert(#game.given == guns, "weapons already owned must be skipped")
local pistols, melee = find("Pistols").menu, find("Melee").menu
open(pistols) assert(find("Pistol", pistols).badge == "Owned")
for row, says in pairs({ ["Pistol"] = "Two handguns at most", ["Klose K17 Pistol"] = "Not given" }) do
    local r = find(row, pistols)
    game.no_room = r.weapon.hash
    game.owned[game.no_room] = nil
    press(row, pistols) run(3) assert(r.badge == says, row .. ": " .. tostring(r.badge))
end
game.no_room = nil
game.accept = 0
assert(press("Machete", melee) == "Refused")
game.accept = 1
press("Give All", melee) press("Give All", melee) run(5)
assert(find("Give All", melee).badge == "Stopped" and #game.given < guns + 10, "a second press stops it")
press("Machete", melee) assert(find("Machete", melee).badge == "Owned")
local thrown = find("Thrown").menu
press("Molotov", thrown) press("Molotov", thrown) assert(#game.given >= guns + 3, "thrown weapons can be topped up")

-- Vehicle
assert(press("Repair and Clean"):find("vehicle first") and press("Turn Upright"):find("vehicle first"))
set("Indestructible", true) set("Endless Fuel", true) set("Endless Nitrous", true) set("Seatbelt", true)
assert(game.belt == true)
game.vehicle = "car" run(1)
assert(game.invincible.car and game.burst.car == false and game.fuel.car == 1 and game.nitro.car == 1)
for _, what in ipairs({ " wheels", " parts", " dents" }) do assert(game.burst["car" .. what] == false, what) end
assert(press("Repair and Clean") == "Like new" and press("Turn Upright") == "Upright")
game.vehicle = "bike" run(1)
assert(game.invincible.car == false and game.burst.car == true and game.fuel.car == 0, "the car left behind is normal again")
for _, what in ipairs({ " wheels", " parts", " dents" }) do assert(game.burst["car" .. what] == true, what) end
assert(game.invincible.bike and game.nitro.bike == nil, "no nitrous for one without it")
game.vehicle, game.gone = nil, "bike" run(1)
assert(game.invincible.bike == true, "a car that is gone must not be touched")
game.gone = nil
set("Indestructible", false) set("Endless Fuel", false) set("Endless Nitrous", false)

-- Your vehicle
local SEDAN = "0xBF0A70C52349C98F"
game.made, game.answers, game.comes = {}, {}, true
assert(press("Make This Mine"):find("vehicle first") and press("Spawn My Vehicle"):find("Save one"))
game.vehicle, game.cars.car, game.parts.car = "car", SEDAN, { [77] = true, [0x1111] = true, [0xFFFF2222] = true }
assert(press("Make This Mine") == "Saved" and store.vehicle == SEDAN .. " 00001111 FFFF2222", store.vehicle)
assert(game.kept.car and game.owned_car.car and not game.parts.car[77], "yours: it stays, and has no tracker")
assert(press("Spawn My Vehicle"):find("in it"))
-- It still exists: the same one comes, in front of you
game.vehicle, game.pos = nil, { 100, 200, 26 }
open() press("Spawn My Vehicle")
assert(#game.made == 0 and open_page == nil and tips[#tips]:find("is here"))
assert(game.moved[1] == "car" and math.abs(game.moved[2] - 94.015) < 0.01 and math.abs(game.moved[3] - 200.424) < 0.01)
assert(game.moved[4] == 26 and game.moved[5] == 1.5, "on the ground, facing your way")
game.vehicle = "bike" press("Spawn My Vehicle") assert(math.abs(game.moved[2] - 90.025) < 0.01, "further away from a vehicle")
game.vehicle, game.ground = nil, -40
press("Spawn My Vehicle") assert(game.moved[4] == 1, "water: on the surface") game.ground = 25
-- A wreck, or gone after a restart: a new one gets the saved parts, and only once the game has fitted its own
game.moved, game.wreck, game.loaded, game.answers, game.shy = nil, "car", false, { 0, 0 }, 0xFFFF2222
press("Spawn My Vehicle") run(1) assert(#game.made == 0 and game.asked_model == SEDAN and not game.kept.car)
press("Spawn My Vehicle") game.loaded = true run(5)
assert(#game.made == 3 and not game.moved, "asks again while the game is busy, and only for one vehicle")
assert(game.made[3][1] == SEDAN and game.made[3][4] == 26 and game.made[3][5] == 1.5)
assert(game.parts.new3[0x1111] and game.parts.new3[0xFFFF2222], "a part the game did not take is tried again")
assert(not game.parts.new3[77] and not game.parts.new3[0x3333] and game.kept.new3 and game.owned_car.new3)
assert(not game.asked_model and tips[#tips]:find("is here"))
press("Spawn My Vehicle") run(1) assert(#game.made == 3 and game.moved[1] == "new3", "from now on that one comes")
-- A boat, with one of the same model already lying there
game.gone, game.kind, game.near = "new3", 12294, { car = "other", model = SEDAN, x = 94, y = 200 }
press("Spawn My Vehicle") run(3) assert(#game.made == 4 and game.kept.new4 and not game.kept.other)
-- Refused, or it never comes: says so, and the next try works
game.gone, game.near, game.answers = "new4", nil, { -1 }
press("Spawn My Vehicle") run(1) assert(tips[#tips]:find("refused") and not game.asked_model)
game.near = { car = "other", model = SEDAN, x = 94, y = 200 }
game.comes = false press("Spawn My Vehicle") run(6) assert(tips[#tips]:find("did not come") and not game.asked_model)
assert(not game.kept.other, "a stranger's car of the same model is not taken for it") game.near = nil
game.comes = true press("Spawn My Vehicle") run(3) assert(tips[#tips]:find("is here"))
-- A mission's own vehicle is not taken from it, and saving another lets the first one go
local last = "new" .. #game.made
game.parts.van = {}
game.vehicle, game.mission, game.cars.van, game.gone = "van", "van", "0x00000000000000AB", nil
assert(game.kept[last] and press("Make This Mine") == "Saved" and store.vehicle == "0x00000000000000AB ", store.vehicle)
assert(not game.kept[last] and not game.kept.van)
game.vehicle, game.cars.van = "van", "0x0000000000000000"
assert(press("Make This Mine") == "No answer" and store.vehicle == "0x00000000000000AB ", "nonsense is not saved")
store.vehicle = "nonsense" game.vehicle = nil assert(press("Spawn My Vehicle"):find("Save one"))
game.vehicle, game.mission = "car", nil press("Make This Mine")
game.vehicle, game.wreck, game.near, game.pos, game.moved = nil, nil, nil, { 10, 20, 30 }, nil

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
set("Game Speed", "x0.5") assert(game.speed == 0.01, "the choice waits for the menu to close")
UI.close_all() run(0.1) assert(game.speed == 0.5)
open() run(0.1) game.ped = nil run(0.1) assert(game.speed == 0.5, "never holds a game that is loading")
game.ped = "ped2" run(0.1) assert(game.speed == 0.01)
-- Faster than normal: the game is told to take the highest speed, and only while it has to be
set("Game Speed", "x2") assert(game.speed == 0.01 and not game.pokes)
UI.close_all() run(1) assert(game.speed == 2 and game.pokes == 1)
open() run(0.1) assert(game.speed == 0.01 and not game.highest, "the menu still holds the game")
set("Game Speed", "x1.5") UI.close_all() run(1) assert(game.speed == 1.5 and game.highest)
open() set("Game Speed", "Normal") UI.close_all() run(1) assert(game.speed == 1 and not game.highest)
game.build, game.pokes = "another", 0
open() set("Game Speed", "x2") assert(tips[#tips]:find("cannot run faster"))
UI.close_all() run(1) assert(game.speed == 1 and game.pokes == 0, "another build is never written to")
game.build = nil open() run(0.1) UI.close_all() run(1) assert(game.speed == 2)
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
assert(game.speed == 1 and not game.highest and game.belt == false and not game.kept.car, "your vehicle belongs to the game again")
-- Story mode only. As soon as the game has multiplayer, everything is taken back and stays off until the next start.
local function fresh()
    game.multiplayer, game.shared, game.vehicle, game.loaded, game.waypoint, open_page, menu, tips = false, 0, "car", true, true, nil, nil, {}
    keys.F1, keys.F3 = nil, nil
    assert(loadfile("flamingo.luau"))()
    run(1)
end
local function is_off(why)
    assert(#tips == 1 and tips[1]:find("story mode only"), why)
    assert(not game.invincible.ped2 and not game.invincible.car and not game.clock_stopped and not game.blind["ped2 police"], why)
    assert(game.speed == 1 and not game.highest and game.max_wanted == 6 and game.cleaned, why)
    local wanted, moved, given = 5, nil, #game.given
    game.wanted, game.moved, open_page = wanted, moved, nil
    menu_key() key("F1", 2) key("F3", 1)
    assert(open_page == nil and game.wanted == 5 and game.moved == nil and #game.given == given and #tips == 1, why)
    game.multiplayer, game.shared = false, 0
    menu_key() run(1) assert(open_page == nil, "off until the game starts again")
end
for why, go in pairs({
    ["the game has multiplayer"] = function() game.multiplayer = true end,
    ["other players see this character"] = function() game.shared = 1 end,
    ["no answer"] = function() game.multiplayer = nil end,
}) do
    fresh()
    menu_key() assert(open_page == menu, "opens in story mode") menu_key() assert(open_page == nil and #tips == 0)
    set("God Mode", true) set("Sneaky", true) set("Never Wanted", true) set("Indestructible", true) set("Stop the Clock", true) menu_key() set("Game Speed", "x2") menu_key() run(1)
    assert(game.invincible.ped2 and game.invincible.car and game.clock_stopped and game.max_wanted == 0 and game.speed == 2)
    game.cleaned = false
    menu_key() go() run(0.1) assert(open_page == nil, "the menu closes")
    is_off(why)
end
fresh() key("F1") game.loaded = false game.shared = 1 run(0.1) assert(not game.frozen.car, "never leaves you frozen")

-- It never connects to anything, and uses nothing of VISE but this.
local uses = { native = 1, gameui = 1, input = 1, storage = 1, memory = 1, log = 1, on_tick = 1, on_unload = 1 }
for line in io.lines("flamingo.luau") do
    for word in line:gsub("%-%-.*", ""):gmatch("vise%.([%w_]+)") do assert(uses[word], "new use of VISE: " .. word) end
end

print("flamingo: all checks passed (" .. guns .. " guns)")
