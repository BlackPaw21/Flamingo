-- Flamingo 1.3.0, a light story-mode trainer for GTA VI (build 1.0.2.1), made for a controller or the keyboard.
-- https://github.com/BlackPaw21/Flamingo, MIT License, copyright (c) 2026 BlackPaw21
--
-- Install: put this file into VISE's scripts folder (VISE 0.9.10 or newer). Mangrove does it for you.
-- Use: load your story, then press F12 (controller: LB + D-pad right). The menu's Help tab explains the rest.
-- F1 teleports to the waypoint, F3 clears the wanted level and the heat. The keys can be changed a few lines down.
-- It never changes your character: no models, outfits or looks.
-- Story mode only: it switches itself off in a game that has multiplayer (see is_story). It never connects to anything.
--
-- Kept to syntax plain Lua 5.4 also accepts, so test_flamingo.lua can run it without the game.
-- The UI kit runs the menu inside our own tick, so its rows may call the game directly.

local NAME, VERSION = "Flamingo", "1.3.0"
local KEY_MENU, KEY_TELEPORT, KEY_CLEAR_WANTED = "F12", "F1", "F3"
local PAD_MENU = { "LB", "DPAD_RIGHT" }
local STREAM_TIMEOUT_S = 12      -- the game may sit on a slow disk: allow a slow load
local PLACES = 8
-- The game's speed while the menu is open. Never 0 and never SET_GAME_PAUSED: both can stop the scripts, and this menu with them.
local MENU_SPEED = 0.01
local PAUSE_CONTROLS = { 0xD82E0BD2, 0x4A903C11 }    -- INPUT_FRONTEND_PAUSE and INPUT_FRONTEND_PAUSE_ALTERNATE
local NOBODY = string.rep("\0", 16)                  -- an empty handle
local TRACKER = 0x8C570222                           -- the slot of the part that calls the police

local H = require("vise_helpers")
local Nav = require("world_nav")
local UI = require("ui_kit")
local Draw, Input, Parts = require("ui_kit_draw"), require("ui_kit_input"), require("ui_kit_parts")
local COLORS = require("ui_kit_look").colors

-- The kit draws at most 360 sprites a frame, and every letter is one: past that the text on the right just ends.
-- So the round ends of a switch are two circles here (3 sprites, not 7) and the faintest lines are left out.
-- test_flamingo.lua counts what every row needs.
local round_rect, rect = Draw.round_rect, Draw.rect
Draw.round_rect = function(x, y, w, h, r, c)
    if w <= h or r < h / 2 - 0.01 then return round_rect(x, y, w, h, r, c) end
    Draw.shape("circle", x, y, h, h, c)
    Draw.shape("circle", x + w - h, y, h, h, c)
    rect(x + h / 2, y, w - h, h, c)
end
Draw.rect = function(x, y, w, h, c, heading)
    if c ~= COLORS.tab_edge and c ~= COLORS.list_line2 then rect(x, y, w, h, c, heading) end
end

-- The game's own picture of a weapon, under its text on the right. The game loads it when it is first asked for, which takes
-- a moment, and has room for 100 of them, so only the one on show is kept.
local PICTURE_Y, PICTURE_H = 340, 320
local shown                      -- the key of the picture on show
local function show_picture(key, x, shape)
    if shown and key ~= shown then vise.gameui.texture_set_release(shown) end
    shown = key
    if not key or not vise.gameui.texture_set(key) or Draw.state.skipped then return end
    local w, h = PICTURE_H * (shape or 1) / Draw.width(), PICTURE_H / 1080
    pcall(vise.native.call, "GRAPHICS::_DRAW_SPRITE_WITH_UV", "u64,u64,f32,f32,f32,f32,f32,i32,i32,i32,i32,f32,f32,f32,f32->",
        key, key, x / Draw.width() + w / 2, PICTURE_Y / 1080 + h / 2, w, h, 0, 255, 255, 255,
        math.floor(Draw.state.alpha * 255 + 0.5), 0, 0, 1, 1)
end
local page_detail = Parts.page_detail
Parts.page_detail = function(d, x)
    page_detail(d, x)
    show_picture(d.picture, x, d.shape)
end

-- The game's keyboard map also makes RB of Q and D-pad right of E. So Q went left and right at once,
-- and E changed the value of the row it left. Space, the handbrake, is A as well: on a saved place it asked
-- to empty it and went there too. The pad press can outlast the key by a moment.
-- What the key also presses, and the key that means it:
local TWINS = { Q = { "tab_right", "E" }, E = { "right", "RIGHT" }, SPACE = { "accept", "RETURN" } }
local twin_left = { Q = 0, E = 0, SPACE = 0 }
local poll = Input.poll
Input.poll = function(dt)
    poll(dt)
    for key, twin in pairs(TWINS) do
        twin_left[key] = vise.input.is_down(key) and 0.3 or twin_left[key] - dt
        if twin_left[key] > 0 and not vise.input.is_down(twin[2]) then Input.consume(twin[1]) end
    end
end

-- Names and hashes from ViceHook's menu/weaponlist.h (github.com/0x000NULL/vicehook). Its licence is at the end of this file.
-- Third: the key of the game's own picture of it, from ViceHook's menu/nativepictures.h. Only the key, no picture is in here,
-- and without its 0x, because VISE's script check takes every such number for a call of the game.
-- Fourth: how many times wider than high the picture is, when it is not square. Four weapons have no picture.
local GROUPS = {
    { title = "Pistols", gun = true, count = 1, list = {
        { "Duke 1922 Pistol", 0x63701876, "A065CBB863A2A541" },
        { "Fairview Kalinga .50", 0x29EB8AE0, "F608BA391808452D" },
        { "Girardi ES9 Pistol", 0x362C337E, "29F45D1CA0261D0D" },
        { "Klose K17 MCD Pistol", 0x58A6DAA2, "7D16612A59DC78C1" },
        { "Klose K17 Pistol", 0x5875B5DC, "D4088950DC370E89" },
        { "Pistol", 0x7F0243FE },
        { "Schlamm DRX Pistol", 0x9FCAD864, "C52CBA11016DA743" },
        { "Scorpio Nipper .38", 0xA0F6D6A7, "3CDB1BD346BBF5D1" },
    } },
    { title = "Revolvers", gun = true, count = 1, list = {
        { "Duke Mustang .357 Revolver", 0x63900E61, "D8E16398D7A2A2E9" },
        { "Hawk & Little .38", 0xB0942FB7, "03245BAC152460E1" },
        { "Hawk & Little Morgan", 0x796A1F2A, "2E77F6F96A29ADE1" },
        { "Scorpio Akulus Revolver", 0xA96D4140, "F35F6D13097B50D3" },
        { "Wortham WCR1", 0x40C2BFB8, "5A8828D4DE5B20C0" },
    } },
    { title = "SMGs", gun = true, count = 1, list = {
        { "AdB PD-90", 0x78F78BAD, "5A449E40013E8227", 2 },
        { "BZI Vatra", 0x5EA6E528, "C2F28D82AD38ABDC", 2 },
        { "Deever Tech DSG SMG", 0x3B209582, "3B4B26E757C11C38", 2 },
        { "Schlamm DW-9 SMG", 0x42A2194A, "86ABB31FD9DFDB9A", 2 },
        { "Vom Feuer VF5", 0x9B877501, "806F4AE05A557B93", 2 },
        { "Vom Feuer VF5C", 0xEDDA1BF8, "E5994AB68C0D5C4B", 2 },
        { "Wortham W-10", 0x241C85A2, "3049C80DA0CE7E14", 2 },
        { "Zhang Wu Type 9", 0x817F229B, "8743C86CDA6AD42E", 2 },
    } },
    { title = "Shotguns", gun = true, count = 1, list = {
        { "Fortune & Son Gorse 425", 0x73C0E6BD, "055171CFAF03BF02", 2 },
        { "Fortune & Son Moreland 850", 0xF238661C, "F539EDA79B4BA5CD", 2 },
        { "Girardi AZ1200 Shotgun", 0x2E40179C, "448C1ADA49161F3F", 2 },
        { "Girardi Super400 Shotgun", 0xA4C51AAE, "319E627B8BAB7B85", 2 },
        { "Girardi Verro Shotgun", 0x218CBD7D, "6E858DB58F5A2BED", 2 },
        { "Goodwin Comshot 12", 0x8A47693C, "1E27BEC08C5BE4EC", 2 },
        { "Kozlov KVGA-12", 0x62315124, "2E7F9E0200D7712F", 2 },
        { "Mason & Keen Longshot", 0x6EE185AC, "F94EFA1F1FCF19C9", 2 },
        { "Mason & Keen Shortstraw", 0xDD26FA33, "EA117C62DBA42440", 2 },
        { "Shotgun", 0xE33BF980 },
        { "Shrewsbury Drifter Shotgun", 0x3A7F4DE1, "1C0632D580F7CD0A", 2 },
        { "Shrewsbury Hobo Shotgun", 0xF6A49C8C, "3386BBCA0273B2D2", 2 },
    } },
    { title = "Assault rifles", gun = true, count = 1, list = {
        { "AdB FRA", 0xD20C3144, "D2384D96D1BCCE0D", 2 },
        { "Assault Rifle", 0xA13BCF8E },
        { "Duke 556 Assault Rifle", 0x298D4E30, "A214196A68DBA913", 2 },
        { "Hillinger Heathen", 0x1CDD313E, "B4FFA0A94152FA55", 2 },
        { "Kozlov Hind Assault Rifle", 0x01B42DD9, "0484A1DB4AF846DF", 2 },
        { "Kozlov KZ-59", 0x5DD5E66D, "1594E53EA8AC7D61", 2 },
        { "Vom Feuer VF-G1", 0xB371B958, "B3E52EB86C1CE4B4", 2 },
    } },
    { title = "Tactical rifles", gun = true, count = 1, list = {
        { "Hawk & Little Mediator", 0xE685E32F, "149F71498D2A65E0", 2 },
        { "Hillinger M306", 0xACBF3E81, "DE55216BE51CAC80", 2 },
        { "Hillinger M306 TMR", 0xCF339C0D, "C0BFD40F313BCA08", 2 },
        { "Wortham W-14", 0x77080F3E, "EAEC6451D9E57175", 2 },
        { "Wortham W-22", 0x5694B416, "40EA16FC1E663A24", 2 },
    } },
    { title = "Sniper rifles", gun = true, count = 1, list = {
        { "Fairview FF-50", 0xF6F083A9, "4705F9A4F47D3414", 2 },
        { "Fairview FF-SR", 0x2F824957, "553321006931913B", 2 },
        { "Fortune & Son Laird 350", 0x13A8DC79, "36F17A57A308011E", 2 },
        { "Shrewsbury SM-69", 0x3DB03763, "2174427A56FF6BCA", 2 },
        { "Shrewsbury SMS-01", 0xC4E9D4ED, "EE33E7BD9AA5EF8D", 2 },
    } },
    { title = "Machine guns", gun = true, count = 1, list = {
        { "AdB M350", 0xD1882243, "405EB52EB289F993", 2 },
        { "Goodwin LMG 6", 0xF2FB85F4, "2FCEFFB2310F5BAD", 2 },
    } },
    { title = "Launchers", gun = true, count = 1, list = {
        { "Arras Bullhead", 0x9C7767FE, "45BDB927943642CB", 2 },
        { "Deever Tech GLR40", 0x7115D13A, "9417C3FD560C702E", 2 },
        { "Hauners H-AT (H-AT Launcher) 1", 0x1FEF3CBD, "A3F4506D4B50CE39", 2 },
        { "Hauners H-AT (H-AT Launcher) 2", 0x5DDF8E20, "A3F4506D4B50CE39", 2 },
        { "Hillinger Boomer", 0x9A605B86, "B2D6997EBA7D0625", 2 },
    } },
    { title = "Thrown", gun = false, count = 10, list = {
        { "Flash Grenade", 0x82ACE2D4, "A263F3D7B0FC30FD" },
        { "Frag Grenade", 0xC24E18BF, "5DB88ED5A78FCE29" },
        { "Molotov", 0x517AB3F0, "9FD46B264FA6FA8D" },
        { "Sticky Bomb", 0x25EAE03C, "C3699CB10F752C89" },
    } },
    { title = "Special", gun = false, count = 1, list = {
        { "Arras Flasher", 0xCECD88AB, "875C789BC2A45658" },
        { "Coil Shocker", 0xF591E1D5, "3B613984B5A78FAF" },
    } },
    { title = "Melee", gun = false, count = 1, list = {
        { "Aluminum Bat", 0xA856495A, "7F3120FBE6C17119", 2 },
        { "Baseball Bat", 0x29E48687, "FB03B9530FE97961", 2 },
        { "Baton", 0x304358ED, "25F7E15BB92E4F4A", 2 },
        { "Brass Knuckles", 0xE9578D10, "B18FED5D509CF737" },
        { "Bushcraft Knife", 0x8D6185FC, "56403E51FC305FD9" },
        { "Chef's Knife", 0x98E79C22, "5981500BE7A16AF6" },
        { "Claw Hammer (Hammer) 1", 0x3BB4EDF6, "51DAE9904314692F" },
        { "Claw Hammer (Hammer) 2", 0xF59F9D17, "51DAE9904314692F" },
        { "Claw Hammer (Hammer) 3", 0x573FE73A, "380182E26DE9BE69", 2 },
        { "Cleaver", 0xD5B28DE0, "4ECF58387FAF1EA2" },
        { "Club Hammer", 0x92B24A47, "89B4DEFC20766852" },
        { "Combat Knife", 0x4969611C, "7843979D3AC0517F" },
        { "Crowbar", 0xD39BACD9, "AA8C63A1D6F91095", 2 },
        { "Diving Knife", 0xEC26DA4A, "FF98980774FE9C63" },
        { "EDC Knife", 0xBB98E9A9, "58035B3FA0D36B6C" },
        { "Fillet Knife", 0x1F1A340C, "B1BF96A705D2544D" },
        { "Hunting Knife", 0x6B992EEE, "8628420CD1CE12AE" },
        { "Machete", 0xED6E6008, "35033DB14F5A016E", 2 },
        { "Mallet", 0x72E7B75C, "2AFCE452B69FF5C2" },
        { "Pipe", 0x2EDAFB4B, "A72BF84090CFA2FC", 2 },
        { "Pipe Wrench (Wrench) 1", 0xDC972F17, "109EAA8BD63BF1B6" },
        { "Pipe Wrench (Wrench) 2", 0x2ADA4BA0, "987928894D1E2D2E", 2 },
        { "Pool Cue", 0x25DCBACC, "0FFFD4B6D3A371D3", 2 },
        { "Shovel (01a)", 0xFB1F3128, "7875C7574E1F90A3", 2 },
        { "Shovel (02a) 1", 0x57DF654F, "00C5F554F797FB25", 2 },
        { "Shovel (02a) 2", 0xCD41EFD4, "6AD5630E805DE3E2", 2 },
        { "Sledgehammer", 0x027DF103, "C7EA9BC5D7EEE228", 2 },
        { "Spade", 0x44B3E022, "05FA1544347F2D21", 2 },
        { "Survival Knife", 0xA17B7528, "2A18033E9B69B874" },
        { "Switchblade", 0x3DEF9F33, "77AC16EF09D0A08D" },
        { "Torque Wrench", 0xC64CC482, "7CC39510DF651868" },
        { "Vegetable Knife", 0x8A545EC9, "6DF98F68818DCAB7" },
        { "Wrench", 0x6531E559, "0A2D92079C66B02C" },
    } },
    { title = "Tools", gun = false, count = 1, list = {
        { "Binoculars (default)", 0x9B1C613C },
        { "Binoculars (hightech)", 0xA120AF7B, "0C1172252AB59C12" },
        { "Camera", 0xA6023444, "97E2F0503A9F91DE" },
        { "Flashlight", 0xEBA4BBDE, "C4BD3E5E103C3920" },
        { "Gas Can", 0xA2FB1CAE, "C195488543E5143A" },
        { "Metal Detector", 0xD17E2826, "5A431E2067CA6D95", 2 },
    } },
    { title = "Sports", gun = false, count = 1, list = {
        { "Basketball", 0x665A20B5, "A35CF169267CA5EC" },
        { "Fishing Rod", 0xCCCA787D, "457D00B6159906D2", 2 },
        { "Football", 0x300AEA9F, "3AC59655B6AE8FE2" },
        { "Golf Club (Driver)", 0x0208AC5F, "7B5D1ECCE954BB67", 2 },
        { "Golf Club (Iron)", 0x2B14D923, "DDF9FCAAB86696A1", 2 },
        { "Golf Club (Putter)", 0x1D1EABBB, "3A99760567D08B64", 2 },
        { "Golf Club (Wedge)", 0x6D3C24F6, "64C592969CD36DA9", 2 },
        { "Tennis Racket", 0x7B806ACE, "006DDFF2BB2B41F2", 2 },
        { "Volleyball", 0xC35C9BF1, "898ED811D69DCA6C" },
        { "Wheee Disc", 0x48281305, "1F3B3EA39307FD58" },
    } },
    { title = "Other", gun = false, count = 1, list = {
        { "Easter Egg", 0xB77A8708, "5A6E9C96BF3DB89B" },
        { "Girardi ES18 Pistol", 0xB46F4EFE, "E6A4BDC58455201E" },
        { "Golf Club", 0x74FBF8D2, "8881F24B3AC9FEC8", 2 },
        { "Mini Football", 0x9BFBEA47, "430623630D00D0D1" },
        { "Wrench", 0x535741A4, "5D83D63F24BAC900" },
    } },
}

local WEATHER = {
    { "Automatic" }, { "Extra sunny", "extrasunny" }, { "Clear", "clear" }, { "Clouds", "clouds" },
    { "Overcast", "overcast" }, { "Rain", "rain" }, { "Thunderstorm", "thunderstorm" }, { "Hurricane", "hurricane" },
    { "Fog", "foggy" }, { "Snow", "snow" },
}
local SPEED = { { "Normal", 1 }, { "x1.5", 1.5 }, { "x2", 2 }, { "x0.25", 0.25 }, { "x0.5", 0.5 }, { "x0.75", 0.75 } }
local CROWD = { { "Normal", 1 }, { "Half", 0.5 }, { "Few", 0.2 }, { "None", 0 } }

local call = vise.native.call
local ped, last_ped, last_car = nil, nil, nil
local on = {}                    -- the switches that are on, by name
local gives, giving = {}, nil    -- weapon rows waiting; the one the game was asked for
local give_row = nil             -- the "give all" row that shows the progress
local warp, back = nil, nil      -- the teleport in progress; where the last one started
local mine, order = nil, nil     -- your vehicle while it exists; a new one on its way
local weather, weather_left = nil, nil
local traffic, people = 1, 1
local speed, hold = 1, 0         -- the game speed you chose; how long the menu still holds the game
local fast = false               -- the game runs faster than normal
local refresh_left = 0
local locked = false             -- not story mode: off until the game starts again
local page

-- Story mode only. Game build 1.0.2.1 has no multiplayer: there these two always answer no. In a build that has it they can
-- say yes, and then Flamingo stays off. No answer counts as yes. VISE's checker warns about calls that do nothing in this build,
-- which is what we want here, so it skips the two lines.
local function is_story()
    local ok, online = pcall(call, "NETWORK::_CAN_ACCESS_MULTIPLAYER", "->b")    -- vise-validate: ignore
    if not ok or online ~= false then return false end
    local ok_p, shared = pcall(call, "NETWORK::NETWORK_GET_ENTITY_IS_NETWORKED", "h->i32", ped)    -- vise-validate: ignore
    return ok_p and shared == 0
end

-- Says it on the row that was pressed, or as the game's own tip when no row was.
local answered      -- the row with the newest answer: an older one goes, or the letters add up
local function say(text, row)
    vise.log(NAME .. ": " .. (row and row.label .. ": " or "") .. text)
    if not row then return UI.notify(text) end
    row.badge = text
    if row.weapon or row.place then return end      -- these always say what they are
    if answered and answered ~= row then answered.badge = nil end
    answered = row
end

local police    -- the tab, made further down

-- The stars, and the heat that stays after them: what the police and witnesses know about you and your car.
local function clear_wanted(p)
    if police then police:set_value("stars", 0) end
    H.clear_wanted_level(p)
    pcall(call, "LAW::_CLEAR_CRIME_RECORD_FOR_PED", "h,b->", p, true)
    pcall(call, "LAW::_ABSOLVE_PED_CRIMES", "h,i32,h->", p, 0, NOBODY)
    pcall(call, "LAW::_ABSOLVE_PED_FROM_WITNESSES", "h,i32,b->", p, 0, true)
    pcall(call, "LAW::_ABSOLVE_PED_RECOGNITION", "h,u32,h->", p, 0, NOBODY)
    local car = H.current_vehicle(p)
    if car then pcall(call, "VEHICLE::SET_VEHICLE_IS_WANTED", "h,b->", car, false) end
end

-- Game speed --------------------------------------------------------------------------------------
-- The game has seven speeds, for scripts, the weapon wheel and so on, and runs at the lowest. All are 1, so asking for 2 does
-- nothing. One of its own values makes it take the highest instead. No function for scripts sets that value, so it is written
-- through one that puts its result where it is told: how far down from height v the ground is.

local PICK, PICK_CODE = 0x3E957CA, "\x83\x3D\xDF\x20\xCE\x06\x00"    -- "is the value at PICK + 7 + 0x6CE20DF zero?"

-- Where that value is, or nil when the game's code is not the one this was made for.
local function pick_address()
    local ok, base = pcall(call, "VISE::_GAME_IMAGE_BASE", "->u64")
    base = ok and tonumber(base) or 0
    local code = base > 0 and vise.memory.read(base + PICK, #PICK_CODE)
    return code and buffer.tostring(code) == PICK_CODE and base + PICK + 7 + 0x6CE20DF or nil
end

local function set_speed(v)
    if (v > 1) ~= fast then
        local at = pick_address()
        if at then
            fast = v > 1
            local height = fast and 1 or 0
            pcall(call, "MISC::GET_LINE_PLANE_INTERSECTION", "v3,v3,v3,v3,u64->b", 0, 0, height, 0, 0, height - 1, 0, 0, 0, 0, 0, 1, at)
        end
    end
    -- The helper goes no higher than 1. The game moves on by 50 ms per frame at most, so at 30 frames per second x1.5 is the limit.
    if fast then pcall(call, "MISC::SET_TIME_SCALE", "f32->", v) else H.set_time_scale(v) end
end

-- Switches ----------------------------------------------------------------------------------------

local PED
PED = {
    god = function(p, v)
        pcall(call, "ENTITY::SET_ENTITY_INVINCIBLE", "h,b->", p, v)
        pcall(call, "LAW::_SET_CAN_LAW_ARREST_PED", "h,b->", p, not v)
    end,
    stamina = function(p, v) H.set_infinite_stamina(p, v) end,
    -- Three factors: how fast focus fills, how fast it runs out, and its meter. Below 0 leaves one as it is,
    -- and the game takes 0 for 1, so "never" is a very small number. Slot 1 is the one L3 + R3 starts.
    focus = function(p, v)
        local factors = buffer.create(12)
        buffer.writef32(factors, 0, -1)
        buffer.writef32(factors, 4, v and 1e-6 or 1)
        buffer.writef32(factors, 8, -1)
        for slot = 0, 1 do pcall(call, "PLAYER::_SET_PLAYER_SPECIAL_ABILITY_PARAMS", "h,i32,buf->", p, slot, factors) end
    end,
    seatbelt = function(p, v) H.set_seatbelt(p, v) end,
    ammo = function(p, v)
        H.set_infinite_ammo_all(p, v)
        H.set_infinite_ammo_clip(p, v)
    end,
    -- After clearing. Officers in the fight and people already on the phone report again seconds later, so nobody may for a while.
    calm = function(p, v)
        PED.never_wanted(p, v)
        pcall(call, "LAW::_SET_ALL_PEDS_IGNORE_PED_CRIMES", "h,b->", p, v)
        pcall(call, "LAW::_SUPPRESS_WITNESSES_FOR_PED", "h,b->", p, v)
    end,
    never_wanted = function(p, v)
        pcall(call, "PLAYER::SET_MAX_WANTED_LEVEL", "i32->", v and 0 or 6)
        pcall(call, "PLAYER::SET_POLICE_IGNORE_PLAYER", "h,b->", p, v)
        if v then clear_wanted(p) end
    end,
    sneaky = function(p, v)
        pcall(call, "PLAYER::SET_EVERYONE_IGNORE_PLAYER", "h,b->", p, v)
        pcall(call, "PLAYER::SET_POLICE_IGNORE_PLAYER", "h,b->", p, v)
        pcall(call, "LAW::_SET_ALL_PEDS_IGNORE_PED_CRIMES", "h,b->", p, v)
        pcall(call, "LAW::_SUPPRESS_WITNESSES_FOR_PED", "h,b->", p, v)
    end,
    clock = function(_, v) pcall(call, "CLOCK::PAUSE_CLOCK", "b->", v) end,
}
-- What an invincible car still suffers: flat tyres, lost wheels and parts, dents and scratches.
local CAR_CAN = { "VEHICLE::SET_VEHICLE_TYRES_CAN_BURST", "VEHICLE::SET_VEHICLE_WHEELS_CAN_BREAK", "VEHICLE::SET_VEHICLE_CAN_BREAK",
    "VEHICLE::SET_VEHICLE_CAN_BE_VISIBLY_DAMAGED" }
local CAR = {
    car_god = function(c, v)
        pcall(call, "ENTITY::SET_ENTITY_INVINCIBLE", "h,b->", c, v)
        for _, can in ipairs(CAR_CAN) do pcall(call, can, "h,b->", c, not v) end
    end,
    fuel = function(c, v) H.set_min_petrol_level_fraction(c, v and 1 or 0) end,
    nitrous = function(c, v) if v and H.has_nitrous(c) then H.set_nitrous_level(c, 1) end end,
}

-- Another character, a respawn or another car: puts the switches on the new one, takes them off the one left behind.
local function follow(set, now, before)
    for name, fn in pairs(set) do
        if on[name] then
            if before and before ~= now and H.entity_exists(before) then fn(before, false) end
            if now then fn(now, true) end
        end
    end
end

local function set_switch(name, v)
    if v then
        on[name], refresh_left = true, 0
        return
    end
    on[name], refresh_left = nil, 0    -- what is still on may need what this one takes away
    if PED[name] and last_ped then PED[name](last_ped, false) end
    if CAR[name] and last_car and H.entity_exists(last_car) then CAR[name](last_car, false) end
end

-- How long nobody reports you after clearing. After 30 seconds the officers in the fight still came back, after 45 they had left.
local CALM = 60
local calm_left = 0
local function calm_down()
    calm_left = CALM
    clear_wanted(ped)
    set_switch("calm", true)
end

-- Player ------------------------------------------------------------------------------------------

local function heal(row)
    local ok, max = pcall(call, "ENTITY::GET_ENTITY_MAX_HEALTH", "h,b->i32", ped, false)
    if not ok or max < 1 then return say("No answer", row) end
    H.set_entity_health(ped, max)
    say("Healed", row)
end

local function armour(row)
    H.set_ped_armour_all_zones(ped, 100)
    local _, total = H.get_ped_total_armour(ped)
    say(total > 0 and "Full" or "Put a vest on first", row)
end

-- The game's own limit for cash in the pocket. With more than that, shops refuse it.
local WALLET_MAX = 20000

-- What is in the wallet after adding `amount` (0 only reads, less than 0 takes away), or nil.
local function cash(amount)
    local ok, balance = pcall(call, "VISE::_ADD_CASH", "u32,i64->i64", H.CURRENCY_HASHES.PATHSET_PLAYER_CURRENCY, amount)
    return ok and balance >= 0 and balance or nil
end

local function add_wallet(amount, row)
    local had = cash(0)
    if had and had >= WALLET_MAX then return say("The wallet is full", row) end
    local now = had and cash(math.min(amount, WALLET_MAX - had))
    say(now and string.format("$%d now", now) or "Not ready", row)
end

local function fill_wallet(row)
    local had = cash(0)
    local now = had and cash(WALLET_MAX - had)
    say(now and string.format("$%d now", now) or "Not ready", row)
end

local function add_bank(amount, row)
    local ok, credited = H.credit_bank_account(amount)
    say(ok and (credited > 0 and string.format("$%d added", credited) or "The bank is full") or "Not ready", row)
end

-- Weapons -----------------------------------------------------------------------------------------

local function has_weapon(hash)
    local ok, got = pcall(call, "WEAPON::HAS_PED_GOT_WEAPON", "h,u32,i32,b->b", ped, hash, 0, false)
    return ok and got == true
end

-- The game has two places for handguns and small SMGs, and lets a script raise the limit for long guns only.
local function is_short(hash)
    local ok, short = pcall(call, "WEAPON::_IS_WEAPON_A_SHORTARM", "u32->b", hash)
    return ok and short == true
end

local function give_all(lists, row)
    if #gives > 0 then
        gives, give_row = {}, nil
        return say("Stopped", row)
    end
    for _, list in ipairs(lists) do
        for _, r in ipairs(list.rows) do
            if r.weapon then table.insert(gives, r) end
        end
    end
    give_row = row
end

-- One weapon at a time: the game hands it over a few frames after the request.
local function step_gives(dt)
    if giving then
        giving.left = giving.left - dt
        local hash = giving.row.weapon.hash
        local got = has_weapon(hash)
        if not got and giving.left > 0 then return end
        say(got and "Owned" or is_short(hash) and "Two handguns at most" or "Not given", giving.row)
        giving = nil
    end
    local r = table.remove(gives, 1)
    if give_row then give_row.badge = r and (#gives + 1) .. " left" or "Done" end
    if not r then
        give_row = nil
        return
    end
    local w = r.weapon
    if w.count == 1 and has_weapon(w.hash) then
        r.badge = "Owned"
        return
    end
    local inv = H.get_inventory_id_from_ped(ped)
    if inv then H.set_longarm_carry_limit(inv, 50) end
    -- fit 0: equip only if there is room. The default (2) deletes the weapon it replaces.
    local ok, taken = pcall(call, "VISE::_GIVE_ITEM_TO_PED", "h,u32,i32,i32->i32", ped, w.hash, w.count, 0)
    if not ok or taken ~= 1 then return say("Refused", r) end
    giving = { row = r, left = 2 }
end

-- Teleport ----------------------------------------------------------------------------------------
-- The player stays frozen in place while the destination loads, and moves only once there is ground.

local function here()
    local entity = H.current_vehicle(ped) or ped
    local ok, x, y, z = H.entity_coords(entity)
    if not ok then return nil end
    local _, heading = H.entity_heading(entity)
    return { x = x, y = y, z = z, heading = heading, exact = true }
end

local function end_warp(text)
    if H.entity_exists(warp.entity) then
        pcall(call, "ENTITY::FREEZE_ENTITY_POSITION", "h,b->", warp.entity, false)
    end
    H.load_scene_stop()
    pcall(call, "STREAMING::CLEAR_FOCUS", "->")
    warp = nil
    if text then say(text) end
end

local function start_warp(to, row)
    if warp then return end
    if H.is_player_switch_in_progress() then return say("Wait for the switch", row) end
    UI.close_all()
    warp = { entity = H.current_vehicle(ped) or ped, to = to, from = here(), time = 0, ready = 0 }
    pcall(call, "ENTITY::FREEZE_ENTITY_POSITION", "h,b->", warp.entity, true)
    pcall(call, "STREAMING::SET_FOCUS_POS_AND_VEL", "v3,v3->", to.x, to.y, to.z, 0, 0, 0)
    if H.is_load_scene_active() then H.load_scene_stop() end
    warp.scene = H.load_scene_start_sphere(to.x, to.y, to.z, 60, 0)
    say("Loading the destination")
end

local function warp_to_waypoint(row)
    local ok, x, y, z = H.get_waypoint_coords()
    if not ok then return say("Set a waypoint first", row) end
    local ok_h, height = pcall(call, "PATH::GET_APPROX_HEIGHT_FOR_POINT", "f32,f32->f32", x, y)
    if ok_h and height > -150 and height < 2000 then z = height end
    start_warp({ x = x, y = y, z = z }, row)
end

local function step_warp(dt)
    if not H.entity_exists(warp.entity) then return end_warp("Teleport cancelled") end
    local to = warp.to
    warp.time = warp.time + dt
    pcall(call, "STREAMING::REQUEST_COLLISION_AT_COORD", "v3->", to.x, to.y, to.z)
    local ok, loaded = pcall(call, "ENTITY::HAS_COLLISION_LOADED_AROUND_POSITION", "v3->b", to.x, to.y, to.z)
    local ready = ok and loaded == true and (not warp.scene or H.is_load_scene_loaded())
    warp.ready = ready and warp.ready + 1 or 0
    local late = warp.time >= STREAM_TIMEOUT_S
    if warp.ready < 3 and not late then return end
    local ground, found = Nav.resolve_ground_z(to.x, to.y, to.z, to.z)
    if found or (to.exact and not late) then
        -- ponytail: anything below sea level counts as open water, so you land on the surface.
        local z = to.exact and to.z + 0.3 or math.max(ground, 0) + 1
        back = warp.from
        H.teleport_entity(warp.entity, to.x, to.y, z, to.heading)
        end_warp("Teleported")
    elseif late then
        end_warp("No ground found there. You were not moved.")
    end
end

-- Saved places: one line of text each in VISE's own storage.

local function load_place(i)
    local text = vise.storage.get("place" .. i)
    if type(text) ~= "string" then return nil end
    local x, y, z, heading = text:match("^(%S+) (%S+) (%S+) (%S+)$")
    x, y, z, heading = tonumber(x), tonumber(y), tonumber(z), tonumber(heading)
    return x and y and z and heading and { x = x, y = y, z = z, heading = heading, exact = true } or nil
end

-- "3.0 km north-east": how far, and which way on the map.
local function way(from, to)
    local x, y = to.x - from.x, to.y - from.y
    local d = math.sqrt(x * x + y * y)
    if d < 20 then return "Here" end
    -- tan 22.5 degrees splits the circle into eight equal parts
    local ns = math.abs(y) > math.abs(x) * 0.4142 and (y > 0 and "north" or "south") or nil
    local ew = math.abs(x) > math.abs(y) * 0.4142 and (x > 0 and "east" or "west") or nil
    return (d < 1000 and string.format("%.0f m ", d) or string.format("%.1f km ", d / 1000)) ..
        (ns and ew and ns .. "-" .. ew or ns or ew)
end

local function show_place(r, pos)
    local p = load_place(r.place)
    r.badge = p and (pos and way(pos, p) or "Saved") or "Empty"
end

local function save_place(r)
    local p = ped and here()
    if not p then return say("Not ready", r) end
    vise.storage.set("place" .. r.place, string.format("%.2f %.2f %.2f %.4f", p.x, p.y, p.z, p.heading))
    say("Saved", r)
end

local function use_place(r)
    local p = load_place(r.place)
    if p then start_warp(p, r) else save_place(r) end
end

-- F or Y saves over a place, Space or X empties it. Both ask first when something would be lost.
local function place_key(_, action, r)
    if not r or not r.place then return end
    local used = load_place(r.place)
    if action == "extra" and not used then return save_place(r) end
    if not used then return end
    local save = action == "extra"
    UI.confirm(save and "Replace this place?" or "Empty this place?", r.label, function(yes)
        if not yes then return end
        if save then return save_place(r) end
        vise.storage.set("place" .. r.place, "")
        show_place(r)
    end)
end

-- Your vehicle ------------------------------------------------------------------------------------
-- The vehicle you save is kept from being cleared away, so it can be brought to you just as you left it.
-- When it is gone (the game was started again, or it is a wreck) you get a new one of the same model with the saved parts.

-- Every part and paint on a vehicle, as a set of the game's item numbers, or nil. The game makes a list and gives its address.
local function parts_of(car)
    local out = buffer.create(16)
    if not pcall(call, "VEHICLE::_GET_MOD_ITEMS_ON_VEHICLE", "h,buf->", car, out) then return nil end
    local at = buffer.readu32(out, 0) + buffer.readu32(out, 4) * 0x100000000
    local head = at > 0 and vise.memory.read(at, 0x28)
    if not head then return nil end
    local count, size = buffer.readu32(head, 0x08), buffer.readu32(head, 0x10)
    if count < 1 or size < 4 or count * size > 4096 then return nil end
    local list, parts = vise.memory.read(at + 0x28, count * size), {}
    if not list then return nil end
    for i = 0, count - 1 do parts[buffer.readu32(list, i * size)] = true end
    return parts
end

local function tracker_of(car)
    local ok, item = pcall(call, "VEHICLE::_GET_CURRENT_MOD_ITEM_IN_SLOT_ON_VEHICLE", "h,u32->u32", car, TRACKER)
    return ok and item ~= 0 and item ~= 0xFFFFFFFF and item or nil
end

local function let_go()
    if mine and mine.kept and H.entity_exists(mine.car) then
        pcall(call, "ENTITY::SET_ENTITY_AS_NO_LONGER_NEEDED", "buf->", buffer.fromstring(mine.car))
    end
    mine = nil
end

local function make_mine(car)
    if not mine or mine.car ~= car then
        let_go()
        -- One that a mission holds already stays the mission's.
        local ok, held = pcall(call, "ENTITY::IS_ENTITY_A_MISSION_ENTITY", "h->b", car)
        mine = { car = car, kept = ok and not held }
        if mine.kept then pcall(call, "ENTITY::SET_ENTITY_AS_MISSION_ENTITY", "h,b,b->", car, true, true) end
    end
    pcall(call, "VEHICLE::SET_VEHICLE_HAS_BEEN_OWNED_BY_PLAYER", "h,b->", car, true)
    pcall(call, "VEHICLE::SET_VEHICLE_IS_STOLEN", "h,b->", car, false)
    pcall(call, "VEHICLE::_SET_VEHICLE_NEEDS_KEYS", "h,b->", car, false)
    H.set_vehicle_doors_locked(car, 1)
    local tracker = tracker_of(car)
    if tracker then pcall(call, "VEHICLE::_REMOVE_MOD_ITEM_FROM_VEHICLE", "h,u32->", car, tracker) end
end

local function save_mine(row)
    local car = H.current_vehicle(ped)
    if not car then return say("Get in a vehicle first", row) end
    local ok, model = pcall(call, "ENTITY::GET_ENTITY_MODEL", "h->u64", car)
    if not ok or not model:find("^0x%x*[1-9A-Fa-f]") then return say("No answer", row) end
    local parts, tracker = {}, tracker_of(car)
    for item in pairs(parts_of(car) or {}) do
        if item ~= tracker then table.insert(parts, string.format("%08X", item)) end
    end
    table.sort(parts)
    vise.storage.set("vehicle", model .. " " .. table.concat(parts, " "))
    make_mine(car)
    say("Saved", row)
end

-- The nearest vehicle of the ordered model where it should appear. The flags are the ones for cars, boats and helicopters.
local function find_ordered(o)
    for _, flags in ipairs({ 71, 12294, 16386 }) do
        local ok, car = pcall(call, "VEHICLE::GET_CLOSEST_VEHICLE", "v3,f32,u64,i32->h", o.x, o.y, o.z, 5, o.model, flags)
        if ok and car ~= NOBODY and H.entity_exists(car) then return car end
    end
end

local function spawn_mine(row)
    if warp or order then return end
    local text = vise.storage.get("vehicle")
    local model = type(text) == "string" and text:match("^0x%x+") or nil
    if not model then return say("Save one first", row) end
    local inside, at = H.current_vehicle(ped), here()
    if mine and inside == mine.car then return say("You are in it", row) end
    if not at or H.is_player_switch_in_progress() then return say("Not ready", row) end

    -- In front of you, facing your way, on the ground or on the water.
    local ahead = inside and 10 or 6
    local x, y = at.x - math.sin(at.heading) * ahead, at.y + math.cos(at.heading) * ahead
    local ground, found = Nav.resolve_ground_z(x, y, at.z, at.z)
    local z = (found and math.max(ground, math.min(at.z, 0)) or at.z) + 1
    UI.close_all()
    if mine and H.entity_exists(mine.car) then
        local ok, dead = pcall(call, "ENTITY::IS_ENTITY_DEAD", "h->b", mine.car)
        if ok and not dead then
            H.teleport_entity(mine.car, x, y, z, at.heading)
            return say("Your vehicle is here")
        end
    end
    let_go()
    order = { model = model, parts = {}, x = x, y = y, z = z, heading = at.heading, left = STREAM_TIMEOUT_S, tries = 0 }
    for item in text:sub(#model + 1):gmatch("%x+") do order.parts[tonumber(item, 16)] = true end
    order.before = find_ordered(order)
    pcall(call, "STREAMING::REQUEST_MODEL", "u64->", model)
end

local function end_order(text)
    pcall(call, "STREAMING::SET_MODEL_AS_NO_LONGER_NEEDED", "u64->", order.model)
    order = nil
    if text then say(text) end
end

local function step_order(dt)
    local o = order
    o.left = o.left - dt
    if o.left <= 0 then return end_order("Your vehicle did not come. Try again on open ground.") end
    if not o.asked then
        local ok, loaded = pcall(call, "STREAMING::HAS_MODEL_LOADED", "u64->b", o.model)
        if not ok or not loaded then return end
        local ok_c, taken = pcall(call, "VISE::_CREATE_VEHICLE", "u64,v3,f32->i32", o.model, o.x, o.y, o.z, o.heading)
        if ok_c and taken == 0 then return end    -- the game is busy: ask again next time
        if not ok_c or taken ~= 1 then return end_order("The game refused your vehicle") end
        o.asked, o.left = true, 5
    elseif not o.car then
        local car = find_ordered(o)
        -- The game fits the usual parts in the first few frames. Ours have to come after that.
        if car and car ~= o.before then o.car, o.wait, o.left = car, 0.25, 10 end
    elseif not H.entity_exists(o.car) then
        end_order("Your vehicle is gone again")
    elseif o.wait > 0 then
        o.wait = o.wait - dt
    else
        if o.tries == 0 then make_mine(o.car) end
        -- The game does not always take every part at once: look again a moment later, three times at most.
        local have, done = parts_of(o.car) or {}, true
        if next(o.parts) then
            for item in pairs(have) do
                if not o.parts[item] then pcall(call, "VEHICLE::_REMOVE_MOD_ITEM_FROM_VEHICLE", "h,u32->", o.car, item) end
            end
        end
        for item in pairs(o.parts) do
            if not have[item] then
                done = false
                pcall(call, "VEHICLE::_ADD_MOD_ITEM_TO_VEHICLE", "h,u32,b->", o.car, item, false)
            end
        end
        o.tries, o.wait = o.tries + 1, 1.5
        if done or o.tries == 3 then end_order("Your vehicle is here") end
    end
end

-- Menu --------------------------------------------------------------------------------------------

local function action(label, fn, desc)
    return UI.action(label, function(_, r)
        if ped then fn(r) else say("Not in the game yet", r) end
    end, { desc = desc })
end

local function switch(label, name, desc)
    return UI.toggle(label, false, function(v) set_switch(name, v) end, { id = name, desc = desc })
end

local function choice(label, options, fn, desc)
    local names = {}
    for i, o in ipairs(options) do names[i] = o[1] end
    return UI.choice(label, names, 1, function(_, i) fn(options[i][2]) end, { desc = desc })
end

local refresh
page = UI.page({ title = NAME, tabs = {}, on_open = function() refresh() end, on_key = place_key })

page:add_tab({ name = "Player", rows = {
    switch("God Mode", "god", "Nothing hurts you and nobody arrests you."),
    switch("Sneaky", "sneaky", "Nobody notices you. Some missions need it off."),
    switch("Infinite Stamina", "stamina", "Run, swim and climb without getting tired."),
    switch("Infinite Focus", "focus", "L3 + R3 lasts until you press it again."),
    action("Heal", heal, "Fills your health."),
    action("Fill Armour", armour, "Fills the vest you wear. Put one on first."),
    UI.header("Money"),
    action("Wallet + $10,000", function(r) add_wallet(10000, r) end,
        "Up to $20,000. The HUD may show it later."),
    action("Set Wallet to $20,000", fill_wallet,
        "The game's limit. The HUD may show it later."),
    action("Bank + $100,000", function(r) add_bank(100000, r) end, "Goes into your save."),
} })

local gun_lists = {}
local weapon_rows = {
    switch("Infinite Ammo", "ammo", "Ammo never runs out and you never reload."),
    action("Give All Guns", function(r) give_all(gun_lists, r) end,
        "Every gun there is room for, one after another. Press again to stop. You keep the weapons you have."),
    UI.header("One by One"),
}
for _, g in ipairs(GROUPS) do
    local list
    local rows = { action("Give All", function(r) give_all({ list }, r) end, "Press again to stop.") }
    for _, w in ipairs(g.list) do
        local row = action(w[1], function(r) table.insert(gives, r) end)
        row.detail = { body = g.count > 1 and "Gives " .. g.count .. "." or "Adds it.", picture = w[3] and "0x" .. w[3], shape = w[4] }
        row.weapon = { hash = w[2], count = g.count }
        table.insert(rows, row)
    end
    local sub = UI.page({ title = g.title, tabs = {}, on_open = function()
        for _, r in ipairs(list.rows) do
            if r.weapon then r.badge = ped and has_weapon(r.weapon.hash) and "Owned" or nil end
        end
    end })
    list = sub:add_tab({ name = g.title, rows = rows })
    if g.gun then table.insert(gun_lists, list) end
    table.insert(weapon_rows, UI.submenu(g.title, sub, { desc = #g.list .. " to choose from." }))
end
page:add_tab({ name = "Weapons", rows = weapon_rows })

police = page:add_tab({ name = "Police", rows = {
    switch("Never Wanted", "never_wanted", "The police ignore you, whatever you do."),
    UI.slider("Wanted Level", { id = "stars", min = 0, max = 6, step = 1, value = 0,
        desc = "Choosing stars switches Never Wanted off." }, function(v)
        if not ped then return end
        if v == 0 then return calm_down() end
        set_switch("calm", false)
        if on.never_wanted then
            set_switch("never_wanted", false)
            police:set_value("never_wanted", false)
        end
        H.set_wanted_level(ped, v)
    end),
    action("Clear Wanted Level", function(r)
        calm_down()
        say("Cleared", r)
    end, "The heat goes too, and nobody reports you for a minute. **" .. KEY_CLEAR_WANTED .. "** does the same without the menu."),
} })

page:add_tab({ name = "Vehicle", rows = {
    action("Repair and Clean", function(r)
        local car = H.current_vehicle(ped)
        say(car and H.repair_vehicle(car) and "Like new" or "Get in a vehicle first", r)
    end, "Fixes it, washes it and starts the engine."),
    action("Turn Upright", function(r)
        local car = H.current_vehicle(ped)
        local ok, placed = false, false
        if car then
            ok, placed = pcall(call, "VEHICLE::SET_VEHICLE_ON_GROUND_PROPERLY", "h,b,i32,b->b", car, true, 0, true)
        end
        say(car and (ok and placed and "Upright" or "No room here") or "Get in a vehicle first", r)
    end, "Puts the vehicle back on its wheels."),
    UI.header("Your Vehicle"),
    action("Make This Mine", save_mine,
        "Yours for good, and no longer stolen."),
    action("Spawn My Vehicle", spawn_mine,
        "In front of you. Stand in the open."),
    UI.header("Driving"),
    switch("Indestructible", "car_god", "No damage or flat tyres while inside."),
    switch("Endless Fuel", "fuel", "The tank stays full while you are inside."),
    switch("Endless Nitrous", "nitrous", "Refills itself, if the car has it."),
    switch("Seatbelt", "seatbelt", "You never fly through the windscreen."),
} })

local place_rows = {
    action("To the Waypoint", warp_to_waypoint,
        "Takes the vehicle you are in along. **" .. KEY_TELEPORT .. "** does the same without the menu."),
    action("Back Again", function(r)
        if back then start_warp(back, r) else say("No teleport yet", r) end
    end, "To where you were before the last teleport."),
    UI.header("Saved Places"),
}
for i = 1, PLACES do
    local row = action("Place " .. i, use_place,
        "Empty: saves where you stand. Saved: takes you there.")
    row.place = i
    table.insert(place_rows, row)
end
local places = page:add_tab({ name = "Teleport", rows = place_rows })

local world = page:add_tab({ name = "World", rows = {
    UI.slider("Time of Day", { id = "hour", min = 0, max = 23, step = 1, value = 12, format = "%dh",
        desc = "Sets the game's clock." }, function(v) if ped then H.set_clock(v, 0, 0) end end),
    switch("Stop the Clock", "clock", "The time stays as it is."),
    choice("Weather", WEATHER, function(v) weather, weather_left = v, 0.6 end,
        "Automatic gives the weather back to the game. It changes when you close the menu."),
    choice("Game Speed", SPEED, function(v)
        speed = v
        if v > 1 and not pick_address() then say("This game build cannot run faster than normal") end
    end, "x2 needs 40 frames per second: at 30 it runs like x1.5. Starts when you close the menu."),
    UI.header("How Busy It Is"),
    choice("Traffic", CROWD, function(v) traffic = v end, "Fewer cars also help the frame rate. Some missions may need traffic."),
    choice("People", CROWD, function(v) people = v end, "Fewer people also help the frame rate. Some missions may need them."),
} })

local function help(label, body, badge) return UI.action(label, nil, { badge = badge, detail = { body = body } }) end

page:add_tab({ name = "Help", rows = {
    help("Flamingo", "For story mode only: it switches itself off in a game that has multiplayer, and never connects to anything.", VERSION),
    help("Who Made It", "**BlackPaw21** made it. A fan project, not made or endorsed by Rockstar Games."),
    help("Your Looks", "Flamingo never touches the model, outfit or looks of your character."),
    help("Moving", "Arrows or D-pad. Q and E, or LB and RB, change the tab. Left and right change a value.\n\n" ..
        "The game waits while the menu is open."),
    help("Choosing", "Enter or A chooses. Backspace or B goes back. Escape or Start closes the menu.\n\n" ..
        "The answer shows on the row itself."),
    help("Shortcut Keys", "**" .. KEY_MENU .. "** or LB + D-pad right: the menu.\n**" .. KEY_TELEPORT ..
        "** to the waypoint.\n**" .. KEY_CLEAR_WANTED .. "** clear wanted level.\n\n" ..
        "Edit flamingo.luau to change them."),
    help("Two Handguns", "The game lets you carry two handguns or small SMGs: get rid of one for another. " ..
        "Long guns have no such limit."),
    help("Weapons You Have", "They show Owned, and you never lose one. Choosing a thrown weapon again gives more of it."),
    help("Teleporting", "Set a waypoint on the map first. You stand still until the place has loaded. " ..
        "Your vehicle comes along."),
    help("Saved Places", "Choose an empty one to save where you stand, and again to go back.\n\n" ..
        "Space or X empties it, F or Y saves over it."),
    help("What Stays", "Weapons and money go into your save: keep a copy of it. " ..
        "Saved places and your vehicle stay too."),
    help("What Ends", "Every switch, the weather and the game speed end with the game."),
    help("No Ground Found", "The map did not load in time. Try again, or put the waypoint on a road."),
    help("Weapon Refused", "The game does not take that weapon now, for example in a mission."),
    help("Mission Stuck", "Set Traffic, People, Weather and Game Speed back to the first choice, and Sneaky off."),
    help("Report a Problem", "On github.com/BlackPaw21/Flamingo"),
    help("Thanks",
        "**VISE** runs it and draws the menu.\n**ViceHook** has the weapon list."),
} })

-- What the game says now, each time the menu opens.
refresh = function()
    for _, tab in ipairs(page.tabs) do
        for _, r in ipairs(tab.list.rows) do
            if r.kind == "action" and not r.detail and r ~= give_row then r.badge = nil end
        end
    end
    local pos = ped and here()
    for _, r in ipairs(places.rows) do
        if r.place then show_place(r, pos) end
    end
    if not ped then return end
    local ok, stars = H.get_wanted_level(ped)
    if ok then police:set_value("stars", stars) end
    local ok_c, hour = H.get_clock()
    if ok_c then world:set_value("hour", hour) end
end

UI.open_with(function() if not locked then UI.toggle_open(page) end end, { key = KEY_MENU, pad = PAD_MENU })

-- Game --------------------------------------------------------------------------------------------

local PLACE_HINTS = { { "extra", "Save Here" }, { "alt", "Empty" } }

-- While the menu is open the game all but stands still, and Escape or Start closes the menu instead of opening the pause menu.
-- It lasts a moment longer than the menu: that puts the speed back and keeps the closing press from the game.
local function hold_game(dt)
    local leave = vise.input.is_down("ESCAPE") or vise.input.pad_is_down("START")
    if leave then UI.close_all() end
    if UI.busy() or (leave and hold > 0) then hold = 0.3 else hold = hold - dt end
    if hold <= 0 then return end
    set_speed(ped and UI.busy() and MENU_SPEED or speed)
    for _, control in ipairs(PAUSE_CONTROLS) do
        pcall(call, "PAD::DISABLE_CONTROL_ACTION", "i32,u32,b->", 0, control, true)
        pcall(call, "PAD::DISABLE_CONTROL_ACTION", "i32,u32,b->", 2, control, true)
    end
end

-- Ends what is running and takes every switch off. At the end of the script the helpers put the weather back by themselves.
local function stop_all()
    if warp then end_warp() end
    if order then end_order() end
    let_go()
    set_speed(1)
    follow(PED, nil, last_ped)
    follow(CAR, nil, last_car)
end

vise.on_tick(function(dt)
    if locked then return UI.tick(dt) end    -- the kit still gives the controls back to the game
    ped = H.player_ped()
    if ped and not is_story() then
        locked = true
        UI.close_all()
        stop_all()
        H.cleanup()
        return say("Flamingo works in story mode only, so it is off now")
    end
    local r = page:list():current()
    page.extra_hints = r and r.place and PLACE_HINTS or nil
    UI.tick(dt)
    if not UI.busy() then show_picture(nil) end
    hold_game(dt)
    if not ped then return end

    if vise.input.just_pressed(KEY_TELEPORT) then warp_to_waypoint() end
    if vise.input.just_pressed(KEY_CLEAR_WANTED) then
        calm_down()
        say("Wanted level cleared")
    end
    if on.calm and not UI.busy() then
        calm_left = calm_left - dt
        if calm_left <= 0 then set_switch("calm", false) end
    end

    refresh_left = refresh_left - dt
    if refresh_left <= 0 or ped ~= last_ped then
        refresh_left = 0.5
        local car = H.current_vehicle(ped)
        follow(PED, ped, last_ped)
        follow(CAR, car, last_car)
        last_ped, last_car = ped, car
    end
    -- Waits until you stop on one, so passing Hurricane on the way to Fog starts no storm.
    if weather_left then
        weather_left = weather_left - dt
        if weather_left <= 0 then
            weather_left = nil
            H.set_weather(weather, 3)
        end
    end
    -- The game forgets these after every frame.
    if on.sneaky then
        pcall(call, "EVENT::SUPPRESS_SHOCKING_EVENTS_NEXT_FRAME", "->")
        pcall(call, "EVENT::SUPPRESS_AGITATION_EVENTS_NEXT_FRAME", "->")
        pcall(call, "PED::SET_BLOCKING_OF_NON_TEMPORARY_EVENTS_FOR_AMBIENT_PEDS_THIS_FRAME", "b->", true)
    end
    if traffic < 1 then
        H.set_vehicle_density_this_frame(traffic)
        H.set_random_vehicle_density_this_frame(traffic)
        H.set_parked_vehicle_density_this_frame(traffic)
    end
    if people < 1 then
        H.set_ped_density_this_frame(people)
        H.set_scenario_ped_density_this_frame(people)
    end
    if warp then step_warp(dt) end
    if order then step_order(dt) end
    step_gives(dt)
end)

vise.on_unload(function()
    if vise.native.available() and not locked then stop_all() end
end)

vise.log(NAME .. " " .. VERSION .. ": loaded")

-- ViceHook's licence, for the weapon list and the picture keys:
--
-- MIT License
--
-- Copyright (c) 2026 Ethan Aldrich
--
-- Permission is hereby granted, free of charge, to any person obtaining a copy
-- of this software and associated documentation files (the "Software"), to deal
-- in the Software without restriction, including without limitation the rights
-- to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
-- copies of the Software, and to permit persons to whom the Software is
-- furnished to do so, subject to the following conditions:
--
-- The above copyright notice and this permission notice shall be included in all
-- copies or substantial portions of the Software.
--
-- THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
-- IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
-- FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
-- AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
-- LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
-- OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
-- SOFTWARE.
