---
tags: [building]
---
How to build and change [[Rooms]] in Godot. Step by step, and how to add anything else: the README of the project.

**At the top of the 2D view**
- **Rooms** opens one.
- **Hints** writes into the view what you'd only find out by playing: where [[Transition holes|gates]] and [[Tunnels|tunnels]] lead, what's inside things, where a fight starts.
- **Dark** shows a dark room the way it looks in the game.
- A yellow triangle in the Scene panel means something is missing, like a gate that leads nowhere.

`Terrain` and `Backdrop` are locked, so they can't be dragged away by accident.

**Good to know**
- A new room needs a place on [[The map]]: a line in `WorldMap.ROOMS`, in `player/world_map.gd`. Rooms may not overlap there.
- You can't see around corners in a room, see [[The map]]. For an arena or a game, turn on `open` on the room.
- The game remembers what you took, broke and read by the name of the room and of the thing. Rename one, and it's back in old [[Saving|saved games]]. Two things in one room can't have the same name.
- Every [[Trinkets|trinket]], keepsake and material needs a name, a text and a picture.
- Two things to press up at can stand next to each other. Only the nearer one reacts.

- In [[The reef]], put creatures, corals and the like into their group (`Enemies`, `Corals`, `Vessels`...). Then they only exist while you're near: [[Big rooms and pictures]].

Trying it out: [[Testing]]
