# Flamingo

**A light story-mode trainer for GTA VI, in the look of the game's own menus.**

Flamingo is one small script that adds a menu to the game. The menu looks and works like the game's Settings page: tabs at the top,
options on the left, and an explanation of the option you are on at the right. You can use it with a controller or the keyboard.

Use it to try every weapon, to get out of a hopeless chase, to cross the map in seconds, or to set up a sunset with empty streets for
a picture. It stays small on purpose, and it never touches models, outfits or looks.

## What it can do

| Tab | Options |
|---|---|
| **Player** | God mode, infinite stamina, heal, fill armour, maximum health and stamina, money for the wallet and the bank |
| **Weapons** | 117 weapons, throwables, tools and sports items in 15 groups, one by one or all guns at once; infinite ammo. Shows which ones you own |
| **Police** | Never wanted, any wanted level from 0 to 6 stars, clear the wanted level and the heat |
| **Vehicle** | Repair and clean, turn upright, indestructible, endless fuel, endless nitrous, seatbelt |
| **Teleport** | To your waypoint, back again, and 8 places you save yourself. Your vehicle comes along |
| **World** | Time of day, stop the clock, weather, slow motion, fewer cars and people |
| **Help** | This guide, inside the game |

## What you need

- GTA VI story mode on PC, game build 1.0.2.1, with a runner that already starts it.
- [VISE](https://github.com/letilav0/VISE) 0.9.10 or newer. It loads the script and draws the menu.

## Install

**With [Mangrove](https://github.com/BlackPaw21/ManGrove-Release), our mod manager (easiest):**

1. Open Browse and search for "Flamingo".
2. Press Install.

Mangrove also installs new versions of Flamingo for you.

**By hand:**

1. Download `flamingo.luau` from [Releases](../../releases/latest).
2. Put it into the `scripts` folder of your runner, next to the VISE files.

To remove it, delete that file.

## How to use it

1. Start the game and load your story.
2. Press **F12**, or **LB + D-pad right** on a controller. The menu opens.
3. Pick a tab, go to an option and read on the right what it does.
4. Choose it. The answer shows on the same line, for example "Healed", "Owned" or "Get in a vehicle first".
5. Press **F12** again, **Escape** or **Start** to close the menu.

The game waits while the menu is open: time all but stops, and goes on when you close it.

### In the menu

| | Keyboard | Controller |
|---|---|---|
| Move | Arrows | D-pad or left stick |
| Change tab | Q and E | LB and RB |
| Choose, or switch on and off | Enter | A |
| Change a value | Left and right | D-pad left and right |
| Back | Backspace | B |
| Close the menu | Escape or F12 | Start |
| Save over a place | F | Y |
| Empty a place | Space | X |

### Without the menu

| Key | Does |
|---|---|
| F1 | Teleports to the waypoint on your map |
| F3 | Clears the wanted level and the heat |

### Step by step

- **Get weapons:** Weapons, then "Give All Guns". They come one after another; press again to stop. For a single one, open its group.
  You never lose a weapon you carry.
- **Teleport:** set a waypoint on the map and press F1. You stand still until the place has loaded, then you are there.
  "Back Again" on the Teleport tab undoes it.
- **Save a place:** stand there, open Teleport and choose an empty place. Choose it later to go back. Each place shows how far away it is, and in which direction.
- **Help the frame rate:** World, then set Traffic and People to "Half" or "Few".

### Change the keys

Open `flamingo.luau` in a text editor. The three keys are near the top, in the line that starts with `local KEY_MENU`. Save the file, and VISE loads it again.
An update of Flamingo brings the normal keys back.

## Good to know

- **Weapons, money, maximum health and maximum stamina go into your save.** Keep a copy of your save.
- Saved places stay too. Every switch, the weather and the game speed end with the game.
- God mode follows you between Jason and Lucia. The vehicle switches follow you into the next vehicle.
- A saved place inside a building takes your vehicle in with you. Get out first.
- Some missions may need traffic, people or the game's own time. If one is stuck, set those options back.
- It cannot give food, cards or story items, or set Strength, Cardio and Focus.

## If something is wrong

| You see | Try |
|---|---|
| F12 does nothing | Check that VISE is installed and that `flamingo.luau` is in `scripts`. VISE's own menu opens with Insert or F4 |
| "No ground found there" | The map did not load in time. Try again, or put the waypoint on a road |
| "Refused" on a weapon | The game does not take it at the moment, for example in a mission |
| "Put a vest on first" | Armour needs a vest |

Something else? [Open an issue](../../issues) and say what you chose and what happened.

## State of version 1.0.1

New: the game waits while the menu is open, Escape closes the menu instead of opening the pause menu on top of it, and clearing the wanted
level also clears the heat.

The logic is tested with a simulated game (`test_flamingo.lua`), and VISE's own checker accepts every call it makes.
**These three changes have not been tested in the running game yet.** Copy your save before you try them, and please report what does not work.

## For developers

    lua test_flamingo.lua

runs the tests in a second, without the game. The script keeps to syntax that plain Lua 5.4 also accepts.

## Thanks

[VISE](https://github.com/letilav0/VISE) runs Flamingo and draws its menu. The weapon names and ids come from
[ViceHook](https://github.com/0x000NULL/vicehook) (MIT, its licence is at the end of `flamingo.luau`).

MIT License. Flamingo is a fan project and has nothing to do with Rockstar Games or Take-Two Interactive.
