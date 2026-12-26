---
tags: [building]
---
How a room as large as [[The reef]] stays quick, and what to watch out for once real sprites and animations replace the placeholders.

# Only what's near you exists
Creatures, corals, kelp, plankton, pebbles and [[Litter|litter]] sit in groups in the room, called `Enemies`, `Corals` and so on. Each group is a **Nearby** node.

- A bit before something comes into view, it's loaded in the background and then made, a few things per frame.
- Once you're far away it's gone again, and its pictures with it.
- What died or got eaten stays that way until you leave the room. A creature that got away keeps its health. What you carry comes along.
- In the editor you see everything, all the time. Drag new things into the group and save, that's all.

**Not in a group:** gates, [[Save holes]], [[Tunnels]], [[Items|things to pick up]], [[Breakable walls]]. Other things need to find them at any time.

The ground is one piece and always there. That's cheap, even at this size.

# What it brings
Measured with headless test flights through the room, without drawing.

| | The first reef | The large one, before it became caverns |
|---|---|---|
| Work per frame (60 fps allow 16.7 ms) | about 3.5 ms | about 0.6 ms |
| Things there at once | 3020 | 2100 at most |

The reef with its caverns, since December 26: about 0.9 ms per frame, 3900 things at most, loaded in 0.1 s. Rough rock has more edges, and there's more in less space.

With made-up art, 60 pictures the size of the screen and 12 large sprite sheets, on that large reef:

| | Everything at once | Only what's near |
|---|---|---|
| Loading the room | 2 to 3 s | 0.1 to 0.2 s |
| Memory for pictures | 538 MB | 298 MB at most |

# When the real art comes
**Turn on compression when importing.** Click the picture, then *Import*, *Compress, Mode: VRAM Compressed*, *High Quality* on, *Reimport*. Measured with a sheet of 2048 × 2048:

| | Memory | Loading |
|---|---|---|
| Lossless (what Godot does by itself) | 21 MB | 150 ms |
| VRAM Compressed | 5 MB | 6 ms |

It can blur very small, hard-edged pixel art. Look at it, and leave those few on Lossless.

- **Animations are cheap, large pictures aren't.** One sheet of 2048 × 2048 has room for 1024 frames of 64 × 64. One picture behind the whole reef would take about 800 MB.
- **Build backgrounds from pieces** that you use again and again, turned and tinted, like the rocks there now. A unique painting becomes a scene of its own in a Nearby group.
- **One sheet per creature,** with all its animations. Creatures that always live together can share one.
- **Twice the size is four times the memory.** Don't draw larger than it's shown.
- **Different areas, different rooms.** What only one room uses is gone when you leave it.

A goal to stay under: 300 MB for pictures, in any room. `tests/world_bench.tscn` measures it, see [[Testing]].

# See also
[[Building rooms]], [[Rooms]]
