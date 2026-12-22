# Octopus Metroidvania

A 2D metroidvania in Godot 4.8. You're a small octopus with eight arms, four of
which can hold tools so far. All art is placeholder.

Open the folder in Godot and press play, or run `godot --path .`

## Playing

| | Keyboard | Gamepad |
|---|---|---|
| Move and aim | WASD or arrows | D-pad or left stick |
| Jump | Space, Z | A |
| Dash | Shift | X |
| The four arms | H J K L | LT LB RB RT |
| Heal (hold) | F, C | B |
| Menu: tools and abilities | Tab, I | Start |

The menu lists what you can do right now. All keys are in `settings.cfg`.

Things the game doesn't tell you yet:

- **Arms.** Each arm uses the tool in its slot. An empty slot is a bare tentacle:
  press to send it out, press again to pull it back or to throw what it holds.
- **Catching.** Healthy creatures struggle, so weaken them first. A pink bar means
  you can eat it. Bigger ones need more arms: the dots above them show how many.
- **Planting.** Point an arm into the surface you're on and it holds on there. Each
  one makes you faster, lets you lean out, and takes you around corners.
- **Slick (green) walls.** One arm dangles, two arms climb.
- **Between two walls.** Holding one, throw an arm at the other to climb between them.
- **Slash down** in the air to bounce off enemies and spikes.
- **Planks.** Down and jump drops through.
- **Doors.** Up, standing in front of one.
- **Holes.** Up slips you in, if you've learned to squeeze.

## Testing

F1 opens a small panel in the corner. While it's open, the number keys give you
abilities and tools or take them away. What you don't have can be found in the world,
so take something away to try its pickup.

F6 shows hitboxes, F5 reloads `settings.cfg`, R restarts the level. None of this
exists in exported release builds.

`tests/run.sh` runs every test, in about ten seconds.
`tests/eel_sim.tscn` and `tests/combat_sim.tscn` let bots fight, for tuning.

## Where things are

| Folder | |
|---|---|
| `autoload/` | `Settings` (settings.cfg), `Game` (what you own, travelling, restarting), `Debug` |
| `player/` | The octopus, its arms, and the lists of `Abilities` and `Tools` |
| `enemies/` | `Crawler` is the base of them all, `Attacker` of those with real attacks. The eel stands alone |
| `levels/` | The rooms: `reef` (start), `combat_room`, `eel_den` |
| `world/` | What you put in a room: terrain, doors, holes, pickups, rocks, fish |
| `ui/` | HUD, menu, boss bar, hitbox overlay |
| `design/` | Notes and plans. Start with `Metroidvania plan.md` |

## Adding things

- **An ability:** add it to `player/abilities.gd` and `settings.cfg`, and check
  `Game.has(Abilities.YOURS)` in the player. The menu, the debug panel and pickups
  then know about it.
- **A tool:** the same in `player/tools.gd`, plus an icon in `ui/textures/`.
- **A way to gain it:** put `world/pickup.tscn` in a level and set `gives`. In a boss
  room, call that pickup `Reward`. Anything else can call `Game.unlock(...)`.
- **A tunnel:** two or more `world/hole.tscn` with the same `tunnel` name.
- **A new class:** restart the running game. Godot only looks for them at the start.
