---
tags: [building]
---
**While playing**

| Key | |
|---|---|
| F1 | a small panel: give yourself [[Abilities]] and [[Tools]], or take them away. More keys work while it's open, see below |
| F2 | the debug menu: **teleport** to any gate or save hole of any room, and tabs with every switch and button. Also works on the title screen and over the pause menu |
| F3 | fly through walls. Dash makes you faster, a click puts you where the mouse is |
| F4 | numbers: where you are, how fast, what state you're in, and the health of everything |
| F6 | shows the real hitboxes, and only those |
| F7 | invulnerable: nothing costs you [[Health\|hearts]], and they turn gold. [[Spikes]] still send you back |
| F9, F10 | store this moment, and go back to it |
| F11, F12 | stop everything, and go on frame by frame |
| , and . | slower and faster |
| Page Up, Page Down, Home | see less, more (up to 24 times as far, all of [[The reef]]), and back to normal. It stays that way in the next room |
| End | hide the HUD |

**While the F1 panel is open:** the keys next to the names give and take. Insert gives everything but [[Kresnek's pearl]], Backspace brings beaten bosses back, Delete starts a new game, K kills everything, R restarts the room, F5 reloads the settings.

**Only in the debug menu:** a slider for how far you see, seeing what's undiscovered (see [[The map]]), endless [[Ink]], endless jumps, everything dies in one hit, enemies stand still, heal, [[Pearls]] and [[Scrap metal]], and eight stored moments instead of one.

**A stored moment** has the room, the spot, your health, everything you own and everything that has happened. Enemies start fresh. It stays after you close the game. If you load one from another saved game, nothing is saved from then on, so your own [[Saving|saved game]] stays as it is.

**Turning all of it off:** `enabled=false` under `[debug]` in `settings.cfg`. Then there's no menu, no panel and no keys. Exported games never have it. The settings menu has nothing to do with it.

The keys can be changed on the last tab of the debug menu, or in `settings.cfg` under `[debug_keys]`.

F6 in the game shows: red hurts you, white is yours (the [[Slash]], a [[Pebbles and rocks|rock]] you threw), pink is a [[Tentacles|tentacle]], orange can be hit, green is you.

F6 in the Godot editor is something else: it plays only the room that's open. Then you have everything, and nothing is saved.

**On another computer:** Godot has to import the project once before the game starts, or there are only errors. How to do that is in the `README.md`.

**Tests**
- `tests/run.sh` runs all of them. Every room is checked for things that can't be reached or don't work, a new one too.
- `tests/test_room.tscn` is a room with a spot for every way of moving and a plain test enemy of every [[Weight classes|weight class]]. Open it in Godot and press F6. It was [[The reef]] before.
- `tests/creature_room.tscn` has a bay for every new creature. In the game: F2. Those that aren't in the world yet: [[Creature ideas]].
- `tests/current_room.tscn` is for [[Currents]], the [[Double jump]] and the [[Fast fall]]. In the game: F2.
- `tests/reef_test.tscn` plays the ways through the reef, with and without each of the [[abilities]].
- `tests/court_test.tscn` checks the rules of [[Pebble ball]], and `tests/court_sim.tscn` lets bots play against [[Pia]]. Bots are only worth something if a better one also does better: check that first (`drill` lets them throw alone, and Pia too). Alone they come out in the right order. In games they do too at the first two levels. At the third, good and expert are about the same. If a game takes very long, look at it with `LOG=1`: so far it was always something stuck in a loop, a bot or Pia.
- `tests/tools_test.tscn` checks throwing [[Tools]] and getting them back.
- `tests/litter_test.tscn` checks what you can do with [[Litter]], the shy [[Fish]], and looking around.
- `tests/map_test.tscn` checks [[The map]] and what's dark.
- `tests/achievements_test.tscn` checks that every goal of the [[Achievements]] can be reached.
- `tests/debug_test.tscn` checks teleporting, stored moments and the other debug tools.
- `tests/crash.sh` kills the game in the middle of [[saving]].
- `tests/eel_sim.tscn`, `radula_sim` and `combat_sim` let bots fight [[kresnek the devourer|kresnek]], [[radula]] and the [[attacks and openings|enemies with attacks]]. the win tables in the notes are from them. radula's bots only go by what they see, as late as a person would, and have to get a feel for how fast she is.
- `tests/fuzz_sim.tscn` presses random keys, in a fight or all over [[The reef]], and says when something gets stuck or goes missing.
- `tests/world_bench.tscn` measures how long a room takes to load, how much each frame costs, and how much memory it needs: [[Big rooms and pictures]].

see also: [[building rooms]]
