---
tags: [rule]
---
Goals to work towards. They belong to the player: a new game keeps them. Press N (or the right stick on a gamepad), or turn to the last tab of [[The menu]], to see what you have and how far you are with the rest. A new one slides in at the bottom right.

All names and texts are placeholders.

| Name | For |
|---|---|
| Something sharp | the first weapon: [[Slash]] |
| A finer edge | making it better at a [[Rock bench]]. Only listed once you have the one above |
| Hold on tight | [[Suckers]] |
| Strong enough | winning the test of [[Radula]] |
| Not on the menu | beating [[Kresnek the Devourer]], once is enough |
| Good aim | the challenge of the [[Hoop game]] |
| Home game | beating [[Pia]] at [[Pebble ball]] |
| Somebody was here | reading all three [[Lore notes]] |
| There was a wall | five [[Breakable walls]] |
| Far from home | all nine [[Rooms]] |

> [!warning]- Hidden
> The list only says "Hidden" until you have them.
> - **Not the weakest:** out of the den in [[The way out]] before most of the [[Siblings]].
> - **The wall likes you:** a hundred hoops in one run of the [[Hoop game]].

# How it works
Everything is in `autoload/achievements.gd`.

- **Nothing is counted twice.** An achievement doesn't keep a number of its own. It has a goal, and asks what the game remembers anyway: [[What the game remembers]].
- **They come by themselves.** Whenever something is remembered, gained or decided, and in every room you come into, the game looks which goals are reached.
- **Old saved games count.** Continue one, and whatever it has done already is yours. The same goes for goals that are added later.
- **Progress is of this saved game, having it is for good.** So the list can say "0 of 5" in a new game, but never takes one away.
- **They have a file of their own,** apart from [[Saving|the saved games]].
- **Several at once** are shown together, and later ones wait for their turn. In a room without words you only see the name.
- **Not for testing:** a room run on its own from the editor gives none, and neither does a stored moment from another saved game. Abilities given with the debug tools in a real game do count.

# Adding one
1. A name for it, and an entry with `name` and `text`.
2. A line in `progress` that says how far you are, and how far you have to get.
3. If it asks for all of something, like the notes: `tests/achievements_test.tscn` checks that the goal is still right when there are more of them.

`hidden` keeps it secret. `after` only lists it once you have another one, for goals that build on each other.

If the game doesn't remember it yet, remember it where it happens (`Game.remember`), then count that. Only for something in the middle of a game, like the hundred hoops, call `Game.achieve` directly.

They give nothing so far, apart from being there: see [[Open questions]].
