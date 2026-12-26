---
tags: [building]
---
The systems that are there already. **Look here before building a new one:** most things only need an entry in a list that exists. All of it is saved, see [[Saving]].

| What | Where it's kept | Ask for it with |
|---|---|---|
| [[Abilities]] and [[Tools]] you own | `player/abilities.gd`, `tools.gd` | `Game.has(...)`. Give with `Game.unlock` |
| How good a tool is | made at a [[Rock bench]], `player/recipes.gd` | `Game.tool_level(...)` |
| What became of a boss | the boss has a list, `Fate` | `Game.fate(...)`. `set_fate` saves right away |
| [[Pearls]] | a number | `Game.pearls`, `earn_pearls`, `spend_pearls` |
| [[Scrap metal]] and other materials | `player/materials.gd` | `Game.material(...)`, `gain_material` |
| [[Trinkets]], keepsakes | `player/trinkets.gd`, `keepsakes.gd` | `Trinkets.has(...)`, `Keepsakes.has(...)` |
| Things that only happen once: taken, broken, read | by room and name, `world/once.gd` | `Once.done`, `Once.count` |
| Rooms and parts of them you've seen, and what's drawn of that | [[The map]], `player/world_map.gd` | `WorldMap.visited()`, `has_seen` |
| Anything else: scores, whether you've met | a fact with a name | `Game.recall(...)`, `Game.remember` |
| [[Achievements]] | a file of their own, for all saved games | `Achievements.has(...)` |

**How you get further in the game** is all of these together. [[Abilities]] open ways, [[Tools]] get better, [[Pearls]] pay, bosses decide things, and [[Achievements]] look at all of it.

# Showing things
- A page in [[The menu]]: a `MenuPage`, and a line in `ui/game_menu.gd`.
- Something in [[The bag]]: shows up by itself once it's in one of the lists above.
- A menu with switches, like the settings: build on `ui/tab_menu.gd`.
- A short note on the screen: `Game.said`.

# See also
[[Building rooms]], [[Testing]]
