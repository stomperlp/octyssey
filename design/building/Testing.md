---
tags: [building]
---
**While playing**

| Key | |
|---|---|
| F1 | a panel to give yourself [[Abilities]] and [[Tools]]. While it's open: Insert gives everything but [[Kresnek's pearl]], Backspace brings beaten bosses back, Delete starts a new game, F5 reloads the settings, R restarts the room |
| F6 | shows the real hitboxes, and only those |
| F7 | invulnerable: nothing costs you [[Health\|hearts]], and they turn gold. [[Spikes]] still send you back |

F6 in the game shows: red hurts you, white is yours (the [[Slash]], a [[Pebbles and rocks|rock]] you threw), pink is a [[Tentacles|tentacle]], orange can be hit, green is you.

F6 in the Godot editor is something else: it plays only the room that's open. Then you have everything, and nothing is saved.

**On another computer:** Godot has to import the project once before the game starts, or there are only errors. How to do that is in the `README.md`.

**Tests**
- `tests/run.sh` runs all of them. Every room is checked for things that can't be reached or don't work, a new one too.
- `tests/test_room.tscn` is a room with a spot for every way of moving and a plain test enemy of every [[Weight classes|weight class]]. Open it in Godot and press F6. It was [[The reef]] before.
- `tests/creature_room.tscn` has a bay for every new creature. In the game: Settings, Debug, "Creature room". Those that aren't in the world yet: [[Creature ideas]].
- `tests/current_room.tscn` is for [[Currents]], the [[Double jump]] and the [[Fast fall]]. In the game: Settings, Debug, "Current room".
- `tests/reef_test.tscn` plays the ways through the reef, with and without each of the [[abilities]].
- `tests/crash.sh` kills the game in the middle of [[saving]].
- `tests/eel_sim.tscn`, `radula_sim` and `combat_sim` let bots fight [[kresnek the devourer|kresnek]], [[radula]] and the [[attacks and openings|enemies with attacks]]. the win tables in the notes are from them.
- `tests/fuzz_sim.tscn` presses random keys in a fight and says when something gets stuck.

see also: [[building rooms]]
