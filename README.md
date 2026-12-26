# Octyssey: little bit squid

A 2D metroidvania set in the world of the Odyssey, made with [Godot](https://godotengine.org) 4.8. You're a small
octopus with eight arms, four of which can hold tools so far. Grab, throw and eat what lives down there, swing from
rings, climb with your suckers, and get past your sister.

It's an early version: you can play from the first cave to the first two bosses. All art is placeholder, and there's
no sound yet. [`devlog/v0.0.1`](devlog/v0.0.1) has short clips from early on.

**In here:** [Running it](#running-it) · [Playing](#playing) · [Testing](#testing) · [Saving](#saving) ·
[Settings](#settings) · [Where things are](#where-things-are) ·
[Building rooms](#building-rooms-in-the-editor) · [Adding things](#adding-things)

## Running it

There's no finished download yet, so you run it with Godot. That's free, and needs no installation.

1. **Get Godot 4.8** or newer from [godotengine.org/download](https://godotengine.org/download). The standard
   version is enough, you don't need the .NET one. On Arch Linux: `sudo pacman -S godot`
2. **Get the game**, as a [ZIP](https://github.com/stomperlp/octyssey/archive/refs/heads/main.zip) that you unpack, or with git:
   ```sh
   git clone https://github.com/stomperlp/octyssey.git
   ```
3. **Open it:** start Godot, click *Import*, and choose the file `project.godot` in the game's folder. The first
   time takes a moment, because Godot looks through all the files.
4. **Play:** press F5, or the play button at the top right.

Or without the editor, from a terminal in the game's folder:

```sh
godot --headless --import   # only the first time, and after an update
godot --path .
```

(If Godot isn't installed but only downloaded, write the path to that file instead of `godot`.)

**If something's wrong**

- **Lots of errors like `Identifier "SafeFile" not declared`:** Godot hasn't imported the project yet. Run the first
  of the two commands above, or open the project in the editor once.
- **Godot says the project was made with a newer version:** you need 4.8 or later.
- **After an update** (`git pull`) something is missing: import it again, the same way. Your saves stay, they're
  [somewhere else](#saving).
- **The window is too big or too small:** Escape, Settings. Fullscreen, resolution and the size of the texts are there.

## Playing

| | Keyboard | Gamepad |
|---|---|---|
| Move and aim | WASD or arrows | D-pad or left stick |
| Jump | Space, Z | A |
| Dash | Shift | X |
| The four arms | H J K L | LT LB RB RT |
| Throw a tool: hold, and press its arm | Ctrl | right stick up or down |
| Heal (hold) | F, C | B |
| Look around: hold, and point somewhere | G | press the right stick |
| Menu: map | M | press the left stick |
| Menu: bag, everything else you own | I | Y |
| Menu: tools and abilities | Tab | Start |
| Menu: achievements | N | the last tab of the menu |
| From one tab of the menu to the next | Q, E | right stick |
| Pause, settings | Escape | Back |

The four are tabs of one menu; the key of a tab also closes it. The tools tab lists what you can do
right now, the map is drawn when you rest at a save hole. All keys can be changed in the settings.
The table has the keys of an English keyboard; the game shows the ones on yours.

Things the game doesn't tell you yet:

- **Arms.** Each arm uses the tool in its slot. An empty slot is a bare tentacle:
  press to send it out, press again to pull it back or to throw what it holds.
  Anything heavier than a pebble needs winding up: keep holding, and each click makes it fly further.
- **Throwing tools.** Hold Ctrl and press the arm. Until you fetch the tool with a tentacle, that arm is
  a bare one. Whichever arm fetches it, it goes back into its own slot.
- **Picking things up.** Everything you find, and plankton, needs a bare tentacle. Walking over them does nothing.
- **Catching.** Healthy creatures struggle, so weaken them first. A pink bar means
  you can eat it. Bigger ones need more arms: the dots above them show how many.
- **Planting.** Point an arm into the surface you're on and it holds on there. Each
  one makes you faster, lets you lean out, and takes you around corners.
- **Slick (green) walls.** One arm dangles, two arms climb.
- **Between two walls.** Holding one, throw an arm at the other to climb between them.
- **Slash down** in the air to bounce off enemies and spikes.
- **Planks.** Down and jump drops through.
- **Currents.** They carry you along. You can't hold on to anything but a ring in a strong one,
  and only a fast fall (down and jump in mid-water, keep holding jump) gets you down against it.
- **Holes.** Up, standing in front of one. Blue-green rim with an arrow: to another room.
  A pearl inside: rest and save. The golden ones are for everyone, the small violet
  ones only if you can squeeze. Plain dark ones: slip in, if you've learned to
  squeeze.

- **The rock bench.** Press up in front of it to see everything that can be made and what it
  takes. With enough scrap metal and a rock in one arm, pick something, then hit the metal
  with that arm's key. More scrap makes the slash better.

## Testing

While you play (not in exported release builds):

| Key | |
|---|---|
| F1 | a small panel to give yourself abilities and tools, or take them away |
| F2 | the debug menu: teleport to any gate or save hole, every switch and button, stored moments, the keys |
| F3 | fly through walls. Dash is faster, a click puts you where the mouse is |
| F4 | numbers: position, speed, state, and everything's health |
| F6 | the actual hitboxes: red hurts you, white is yours (slash, thrown rock), pink your tentacle, orange can be hit, green is you |
| F7 | invulnerable: your hearts turn gold and nothing costs you any |
| F9, F10 | store this moment, and go back to it |
| F11, F12 | stop everything, and go on frame by frame |
| , and . | slower and faster |
| Page Up, Page Down, Home | see less, see more (up to all of the reef), back to normal |
| End | hide the HUD |

While the F1 panel is open: **Insert gives you everything** (all but the pearl), Backspace brings beaten
bosses back, Delete starts a new game, K kills everything, R restarts the room, F5 reloads `settings.cfg`.
The keys are in `settings.cfg` too, under `[debug_keys]`. **To turn all of this off**, set `enabled=false` under `[debug]` there.

The debug menu also has endless ink and jumps, one-hit kills, enemies that stand still, and eight stored
moments. If you go to a moment from another saved game, nothing is saved from then on, so your save stays as it is.

F2 also takes you to two rooms that aren't in the world: one with new creatures to try out, one with
currents, the double jump and the fast fall.

A new game starts with two bare arms and nothing else (`[abilities]` and `[tools]` in
`settings.cfg`). A single room run from the editor gives you everything.

`tests/run.sh` runs every test, in about half a minute. The editor can stay open.
`tests/crash.sh` kills the game at all sorts of moments and checks the save (a minute).
`tests/eel_sim.tscn`, `tests/radula_sim.tscn` and `tests/combat_sim.tscn` let bots fight, for tuning.
`tests/court_sim.tscn` lets them play pebble ball.
`tests/world_bench.tscn` flies through rooms and measures how long loading and each frame take, and how much memory.
`tests/fuzz_sim.tscn` presses random keys in a fight, or all over the reef, and complains when something gets stuck, leaves the room or hits without a hitbox.

## Saving

Press up at a hole with a pearl in it: you slip in, which heals you and
saves, and come out again when you press a direction. Continue on
the title screen brings you back there. The game also saves right before Radula's test (the hole next to
her becomes yours), when you lose it, and whenever something is decided with her or the eel. Those saves hold
everything you have, but you still come back to your last hole. What you did since the last save is lost
when you quit. Dying brings you back to the hole too (you wake up inside), but you keep what you've found since.

There are eight saves, one for each arm: `user://save_1.cfg` to `save_8.cfg`, each with
the one before it as `.old`. (A `save.cfg` from before that becomes the first.) They have a
checksum: if the game is killed while writing, or the file gets damaged, the older one is
used. (So editing it by hand doesn't work.)

They're in `~/.local/share/octyssey` on Linux (`%APPDATA%\octyssey` on Windows). The game used to
be called "Octopus Metroidvania": saves from then are copied over the first time it starts.

Continue takes the one you played last. A new game goes into an empty arm, and nothing is
written until you rest or meet Radula's test. A single room run from the editor, and tests, never touch them.

## Settings

Escape, then Settings; or from the title screen. What you change goes into
`user://settings.cfg`, which wins over the defaults in `settings.cfg`. If a change in
`settings.cfg` does nothing, that's why: use "Reset this tab".

## Where things are

| Folder | |
|---|---|
| `autoload/` | `Settings` (settings.cfg), `Game` (what you own, travelling, restarting, saving), `Debug` |
| `player/` | The octopus: `player.gd` moves it, its parts are `tentacles`, `grips`, `carrying`, `slash`, `shield`, `squeezing`, `player_visual` and `player_camera`. Also its arms, the lists of what you can own (`Abilities`, `Tools`, `Materials`, `Trinkets`, `Keepsakes`), `Recipes`, and where each room is on the map (`WorldMap`) |
| `enemies/` | `Creature` is the base of them all, `Attacker` of those with real attacks. The eel and Radula stand alone |
| `levels/` | The rooms: `mothers_cave` (start), `cave_exit`, `cave_mouth`, `reef`, `combat_room`, `eel_den`, `eel_cave`, `hoop_room`, `court` |
| `world/` | What you put in a room: terrain, gates, save points, holes, pickups, rocks, hoops, fish, corals, currents, characters |
| `ui/` | Title screen, settings, pause menu, the menu with its four pages (`game_menu.gd`; map, bag, tools, achievements), the debug menu (`debug_menu.gd`; it and the settings are both a `tab_menu.gd`), HUD, dialogs, the bench (`craft_menu.gd` to choose, `forge.gd` to hammer), boss bar, hitbox overlay |
| `addons/room_hints/` | The *Rooms* menu and the hints in the editor's 2D view. The game doesn't use it |
| `design/` | Notes and plans, for Obsidian. Start with `Start here.md` |
| `tests/` | The tests and the bots, and `test_room.tscn`: a room with a spot for every way of moving and every weight of enemy, and `creature_room.tscn` and `current_room.tscn` for trying out new creatures and currents |

## Building rooms in the editor

At the top of the 2D view there are three things of our own (`addons/room_hints`):

- **Rooms** opens a room and shows it from where you start. Look at all of it by zooming out with the wheel.
- **Hints** writes into the view what you'd only find out by playing: where gates and tunnels lead, what's
  inside things, where a fight starts and who's in it, which way a hoop moves and whose turn it is.
- **Dark** shows a dark room the way it looks in the game.

To paint, click `Terrain` in the Scene panel and use the TileMap panel at the bottom. `Terrain` and `Backdrop`
are locked, so you can't move them by accident. Everything else can be dragged around; a new thing is dragged
in from the FileSystem panel. F6 plays just this room. A yellow triangle in the Scene panel (and a yellow
text in the view) means something is missing: a gate that leads nowhere, a tunnel with one end, an empty pickup.

What you've taken, broken and read, and where you saved, is remembered by the **name** of the node: renaming one makes
it new again in everybody's saves, and two in the same room mustn't have the same name.

## Adding things

- **A room:** duplicate a scene in `levels/`, give it a new `title`, repaint it. Connect it with a gate on both
  sides, and give it a place on the map in `WorldMap.ROOMS` (`player/world_map.gd`) where it overlaps no
  other room. `tests/run.sh map things` says if something's missing.
- **A big room:** put what there's a lot of (creatures, corals, plankton, pictures) into a node with the script
  `world/nearby.gd`. It then only exists while you're near. In the editor you see all of it, as always. `margin` is
  how far out of view things are made. Leave gates, holes, pickups and breakable walls out of it, directly in the
  room. `levels/reef.tscn` is built that way; `design/building/Big rooms and pictures.md` has the numbers, and
  what to do about large sprites.
- **Litter:** `world/litter.tscn`: sherds, cloth, stone anchors and nets (`rings` hangs rings on one). `world/cup.tscn`, `jug.tscn`,
  `creel.tscn` and `amphora.tscn` are things to throw (`world/pot.gd`), and a `world/fish.tscn` near an amphora hides in it.
  In a big room they go into the groups `Litter` and `Vessels`. The game is set in the Bronze Age.
- **A room where nothing's hidden behind corners:** turn on `open` on it. Everywhere else, what you haven't seen is dark
  (`world/unseen.gd`, `world/map_maker.gd`).
- **A place that feels large:** `world/wide_view.gd` on a Node2D. While you're in there, the camera backs off.
- **Depth:** `world/distance.gd` on a Node2D draws a row of rocks far away that moves slower than the rest. The reef has three.
- **Rock without straight edges:** turn on `rough` on `Terrain`. It only changes how it looks.
- **Something to craft:** add it to `player/recipes.gd`; the bench lists everything in there. For an
  upgrade, what changes at each level goes into `Tools.INFO` (`player/tools.gd`).
- **An ability:** add it to `player/abilities.gd` and `settings.cfg`, and check
  `Game.has(Abilities.YOURS)` in the player. The menu, the debug panel and pickups
  then know about it.
- **A tool:** the same in `player/tools.gd`, plus an icon in `ui/textures/`. What it does gets its
  own script next to `slash.gd` and `shield.gd`, called from `player.gd`.
- **Another thing to pick up:** extend `Item` (`world/item.gd`) and fill in `_take`.
- **Something a boss leaves behind:** any item in the room. Set `kept = true` on it in the room's `_ready`,
  and call `give_up(from)` with the boss's position when it's beaten.
- **A way to gain it:** put `world/pickup.tscn` in a level and set `gives`. In a boss
  room (`boss_arena.gd`), call that pickup `Reward`. Anything else can call `Game.unlock(...)`.
- **A dark room:** set `darkness` on the level, and light it with `world/glow.tscn`.
  `wordless` hides what holes and pickups are called. With `starts_in`, a new game begins
  inside that hole.
- **A save point:** put `world/save_point.tscn` in a level, on the floor. `small` makes it one of
  the violet ones.
- **Waves of enemies:** `levels/cave_exit.gd` has a list of them at the top (`WAVES`).
- **A cutscene:** `play_scene()` in any level takes the controls away and brings in black
  bars, `play_scene(false)` ends it. Point `player.watch` at what there is to see. The one
  in `levels/cave_exit.gd` (RELIEF) shows how.
- **A crowd:** `world/swarm.gd`, a Swarm node with an `amount`. How it's sent off is in
  `levels/cave_exit.gd`.
- **A way to another room:** `world/gate.tscn`, one in each room, pointing at each other.
- **A breakable wall:** `world/breakable.tscn`, on the floor. `kind` says what it takes:
  weak a pebble (3 hits), normal any weapon (4), strong a boulder (3; `world/rock.tscn`,
  put enough of them nearby, each breaks when it hits).
  For a hidden one turn on `secret` and set `cover` to a shape over what's behind it.
  `world/pearls.tscn` is a heap of pearls to find.
- **A lore note:** `world/lore_note.tscn`, on the floor; set `title` and `lines`. The game remembers that it
  was read.
- **A trinket:** add it to `player/trinkets.gd` (name, text and `picture`), and put `world/trinket.tscn` somewhere with its name in
  `gives`. They have no effect yet; the legs on the tools tab show the ones you have.
- **A keepsake:** the same with `player/keepsakes.gd` and `world/keepsake.tscn`. It shows up in the bag, and so
  does everything else in `player/belongings.gd`.
- **What Radula says, and what comes of it:** `levels/cave_mouth.gd`. Her attacks are in `enemies/radula.gd`, the
  numbers in the Inspector. If you were out of the den before most of your siblings, she says the `EARLY_` lines
  instead and is a bit faster in the test (`test_quickness_early`). `Game.fate(Radula.RADULA)` says how it went (see `Radula.Fate`).
- **Spikes on a ceiling or wall:** paint the spikes tile turned (Z, X, C in the TileMap panel). Nothing holds
  on between spikes, so they close off a ceiling for good.
- **A hoop puzzle:** `world/hoop.tscn` and `world/barrier.tscn`. Give the hoop's `opens`
  and the barrier's `id` the same name; with several hoops, all have to be lit. Hoops can
  go out again (`lit_time`), drift (`move_by`) and be turned. `world/pebble_nest.tscn`
  keeps pebbles coming.
- **The hoop game** (`levels/hoop_room.tscn`): the twenty hoops of the challenge are the nodes
  under `Challenge`, in that order; drag them around as you like. What it pays is on the
  room in the Inspector, and what Shelby says is at the top of `levels/hoop_room.gd`. The
  endless ones come from `world/hoop_maker.gd`. When there are green and red ones, and several at once:
  the constants at the top of `levels/hoop_room.gd`.
- **Pebble ball** (`levels/court.tscn`): the rules and what Pia says are at the top of `levels/court.gd`,
  how good she is in `SKILLS` in `world/pia.gd`.
- **Someone to talk to:** `world/npc.tscn` (or `world/talk_spot.tscn`, only a spot). Connect to `talked`, then use
  `Dialog.say`, or `bark` for something short. `levels/eel_cave.gd` shows how, choices included. `Game.remember`
  and `Game.recall` keep what they need to know next time.
- **An achievement:** add it to `autoload/achievements.gd`, with a line in `progress` that counts it from what the
  game remembers anyway. The rest happens by itself. They stay when you start a new game. What there is to
  count: `design/building/What the game remembers.md`.
- **Pearls** (the money): `PearlShower.pay(player, from, 5)` gives some, `Game.spend_pearls(5)` takes
  them if you have enough. What an enemy leaves is its `pearls`, from and to.
- **A setting:** a default in `settings.cfg` and a line in `ui/settings_menu.gd`. Something for testing goes into
  `ui/debug_menu.gd` instead.
- **Sound:** play music on the bus "Music", the rest on "Effects", so the volumes work.
- **A tunnel:** two or more `world/hole.tscn` with the same `tunnel` name.
- **A new class:** restart the running game. Godot only looks for them at the start.
