![Flamingo, a trainer for GTA VI story mode](docs/banner.png)

# Flamingo

**A light trainer for GTA VI, for story mode only.**

Flamingo is one small script that adds a menu to the game: tabs at the top, options on the left, and an explanation of the option you are on
at the right. You can use it with a controller or the keyboard.

Use it to try every weapon, to get out of a hopeless chase, to cross the map in seconds, or to set up a sunset with empty streets for
a picture. It stays small on purpose, and it never touches the model, outfit or looks of your character.

## Story mode only, and offline

- **It switches itself off online.** Many times a second Flamingo asks the game whether multiplayer is available and whether your character is shared
  with other players. If the game says yes, or gives no clear answer, it closes its menu, ends everything it switched on, and stays off
  until you start the game again.
- **It never connects to anything.** No internet, no account, no telemetry. It uses only the game's own functions and VISE's keys, menu, pictures, saved settings, memory access and log.
- **Do not use it with multiplayer mods.** Nobody tested that lock against them, and they are not what it is made for.
- **It unlocks nothing that has to be paid for,** and it changes no game file. Game speeds above normal change one value in the running game's
  memory, and only until you close the game.

## What it can do

| Tab | Options |
|---|---|
| **Player** | God mode, Sneaky (nobody notices you), infinite stamina, infinite Focus, heal, fill armour, money for the wallet (up to the game's own $20,000) and the bank |
| **Weapons** | 117 weapons, throwables, tools and sports items in 15 groups, one by one or all guns you have room for at once; infinite ammo. Shows a picture of each weapon and which ones you own |
| **Police** | Never wanted, any wanted level from 0 to 6 stars, clear the wanted level and the heat |
| **Vehicle** | Your own vehicle: save it once, spawn it anywhere. Repair and clean, turn upright, indestructible, endless fuel, endless nitrous, seatbelt |
| **Teleport** | To your waypoint, back again, and 8 places you save yourself. Your vehicle comes along |
| **World** | Time of day, stop the clock, weather, game speed from x0.25 to x2, fewer cars and people |
| **Help** | This guide, inside the game |

| Player | Weapons |
|---|---|
| ![The Player tab](docs/player.png) | ![The Weapons tab](docs/weapons.png) |
| **Vehicle** | **Teleport** |
| ![The Vehicle tab](docs/vehicle.png) | ![The Teleport tab](docs/teleport.png) |
| **World** | **One weapon group** |
| ![The World tab](docs/world.png) | ![The list of pistols](docs/pistols.png) |

The pictures show version 1.2.0 in the running game. Since 1.3.0 the page of a weapon group also shows the weapon you are on, under its name on the right.

## What you need

- GTA VI story mode on PC, game build 1.0.2.1, already running on your PC.
- [VISE](https://github.com/letilav0/VISE) 0.9.10 or newer. It loads the script and draws the menu.

## Install

**With [Mangrove](https://github.com/BlackPaw21/ManGrove-Release), our mod manager (easiest):**

1. Open Browse and search for "Flamingo".
2. Press Install.

Mangrove also shows new versions and installs them when you press "Check for updates".

**By hand:**

1. Download `flamingo.luau` from [Releases](../../releases/latest).
2. Put it into the `scripts` folder beside the VISE files.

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
| F3 | Clears the wanted level and the heat. Nobody reports you for a minute after that |

### Step by step

- **Get weapons:** Weapons, then "Give All Guns". They come one after another; press again to stop. For a single one, open its group.
  You never lose a weapon you carry. The game has room for two handguns or small SMGs; only long guns can go beyond their limit.
- **Teleport:** set a waypoint on the map and press F1. You stand still until the place has loaded, then you are there.
  "Back Again" on the Teleport tab undoes it.
- **Save a place:** stand there, open Teleport and choose an empty place. Choose it later to go back. Each place shows how far away it is, and in which direction.
- **Your own vehicle:** get in, open Vehicle and choose "Make This Mine". From then on "Spawn My Vehicle" puts it in front of you.
  Stand in the open when you do. If it was destroyed, or you started the game again, you get a new one with the same paint and parts.
- **Move unseen:** switch on "Sneaky" on the Player tab. People and police do not react to you or to what you do.
- **Lose the police:** press F3. The officers who are after you give up and leave, and nobody reports you for a minute. Drive away in that time.
- **Stay focused:** switch on "Infinite Focus" on the Player tab, then press L3 + R3 as usual. Focus lasts until you press it again.
- **Skip the boring parts:** World, then set Game Speed to "x1.5" or "x2". It starts when you close the menu.
- **Help the frame rate:** World, then set Traffic and People to "Half" or "Few".

### Change the keys

Open `flamingo.luau` in a text editor. The three keys are near the top, in the line that starts with `local KEY_MENU`. Save the file, and VISE loads it again.
An update of Flamingo brings the normal keys back.

## Good to know

- **Weapons and money go into your save.** Keep a copy of your save.
- The money display of the game can show the old amount for your wallet until you save and load. The money is there.
- Saved places and your own vehicle stay too. Every switch, the weather and the game speed end with the game.
- God mode also stops arrests, and it follows you between Jason and Lucia. The vehicle switches follow you into the next vehicle.
- A new copy of your vehicle has the paint and parts, but not the old number plate text, dirt or damage.
- Switch Sneaky off for a mission in which people have to notice you.
- Game speed x2 needs 40 frames per second. At 30 it runs like x1.5, because the game never moves on by more than 50 ms per frame.
- At x1.5 and x2 the weapon wheel and the game's own slow-motion moments do not slow the game down.
- A saved place inside a building takes your vehicle in with you. Get out first.
- Some missions may need traffic, people or the game's own time. If one is stuck, set those options back.
- The weapon pictures are the game's own, and the game loads them. Flamingo contains none. Four entries have no picture: "Pistol", "Shotgun",
  "Assault Rifle" and "Binoculars (default)".
- It cannot give food, cards or story items, or raise the skills Strength, Cardio and Focus.

## If something is wrong

| You see | Try |
|---|---|
| F12 does nothing | Check that VISE is installed and that `flamingo.luau` is in `scripts`. VISE's own menu opens with Insert or F4 |
| "No ground found there" | The map did not load in time. Try again, or put the waypoint on a road |
| "Flamingo works in story mode only, so it is off now" | The game said that it is online, or did not answer. Start the game again and load your story |
| "Two handguns at most" | The game has two places for handguns and small SMGs, and both are taken. Get rid of one, then try again |
| "Refused" on a weapon | The game does not take it at the moment, for example in a mission |
| "Your vehicle did not come" | There was no room for it. Go to a road or an open place and try again |
| "This game build cannot run faster than normal" | Rockstar changed the game. Slow motion still works; faster speeds need a new version of Flamingo |
| "Put a vest on first" | Armour needs a vest |
| The wanted level stays at 0 | Some places, such as a private rooftop, give no stars. Go to the street |
| A shop does not take your cash | You have more than the $20,000 the game allows in your pocket. Choose Player, "Set Wallet to $20,000" |

Something else? [Open an issue](../../issues) and say what you chose and what happened.

## State of version 1.3.0

New:

- **Weapon pictures:** go to a weapon in the menu and see the game's own picture of it on the right, for 113 of the 117.

All 113 pictures were seen loading in the running game, on game build 1.0.2.1 with VISE 1.0.1, each in less than 0.2 seconds.
Nothing else changed since version 1.2.0. Every option of that version except Endless Nitrous was tried in the running game with VISE 0.9.10.

**Not proven:**

- Weapon pictures with VISE 0.9.10: its manual says they work, but they were tried with 1.0.1 only.
- Endless Nitrous: no vehicle with nitrous was found to try it with.
- Seatbelt: the game accepts it, but nobody flew out of the car in heavy crashes without it either.

## For developers

    lua test_flamingo.lua

runs the tests in a second, without the game. The script keeps to syntax that plain Lua 5.4 also accepts.

## Thanks

[VISE](https://github.com/letilav0/VISE) runs Flamingo and draws its menu. The weapon names, ids and picture keys come from
[ViceHook](https://github.com/0x000NULL/vicehook) (MIT, its licence is at the end of `flamingo.luau`).

MIT License. Flamingo is a free, unofficial fan project. It is not made, endorsed or supported by Rockstar Games or Take-Two Interactive.
You use it at your own risk.
