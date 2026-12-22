# v0.0.1

The first playable version: an octopus with four working arms, two rooms, nine
kinds of enemies and placeholder art. Made in Godot 4.8.

## Clips

| Clip | Shows |
| --- | --- |
| [run-jump-and-float](run-jump-and-float.mp4) | Short hop, full jump, gliding across the spike pit |
| [ink-dash](ink-dash.mp4) | A tapped dash over the pit, then a held one steered in a loop |
| [wall-and-ceiling-climb](wall-and-ceiling-climb.mp4) | Climbing, wall jumps, crawling along a ceiling above spikes |
| [slash-and-pogo](slash-and-pogo.mp4) | Slashing crawlers, bouncing off spikes with a down-slash |
| [grapple-and-swing](grapple-and-swing.mp4) | Hand over hand along the rings, hanging between two of them |
| [grab-throw-and-eat](grab-throw-and-eat.mp4) | Eating a weakened enemy to heal, throwing a pebble, throwing one enemy at another |
| [planted-tentacles](planted-tentacles.mp4) | Four-arm sprint, walking on two tentacles, going all the way round a platform |
| [slick-wall-climb](slick-wall-climb.mp4) | Climbing between two slick walls, then up one with two arms |
| [shell-shield](shell-shield.mp4) | Blocking a snapper and a lancer, then hitting back |
| [tool-menu](tool-menu.mp4) | Moving the slash and shield to other arms, then using them there |
| [enemy-attacks](enemy-attacks.mp4) | Dodging the snapper, lancer and puffer |
| [lifting-big-enemies](lifting-big-enemies.mp4) | Two arms for a brute, three for a shellback, four to stun a leviathan |
| [gates-between-levels](gates-between-levels.mp4) | Through the door to the arena and back |

The clips were played by a script pressing the game's own inputs. Enemies were
placed by hand, and the help text is hidden.

## Features

### Movement
- Watery running and jumping: speed eases in and out, falls start slowly, and
  holding jump goes higher.
- Float: keep holding jump while falling to sink slowly. A slash or a hit stops it.
- Ink dash in 8 directions. Hold it to go further and steer, for more ink.
- Climb walls, crawl along ceilings, wall jump.
- Coyote time, jump buffering and corner forgiveness.
- Planks you can jump up through and drop down from.

### Four arms
- Each arm has its own button and works separately: hold two things at once, or
  grapple with one arm while carrying with another.
- An arm with a tool uses the tool. An empty one is a bare tentacle that grabs,
  throws, eats, grapples and swings.
- Grapple rings: hang, swing from one to the next, hang between two.
- Plant arms on the surface you're on. Each one makes you faster, they carry you
  round corners, and you can lean out or walk around on them.
- Hold two opposite surfaces (wall to wall, floor to ceiling) and move between them.
- Slick walls: one arm only dangles, two can climb.
- Aim help, with brackets around whatever a tentacle would grab.

### Tools
- Slash: aimed in any direction. Hits refill ink; a down-slash bounces off enemies
  and spikes.
- Shell shield: blocks from the front or from above. Each block costs ink and dazes
  the attacker. Without enough ink it breaks for a moment.
- Tool menu: pauses the game to choose what each arm carries. The four legs are
  shown but locked.

### Health and ink
- 5 masks and an ink bar. Hold heal to turn ink into masks.
- Eating a weakened enemy restores lots of ink, and most kinds also heal.
- Snacks give a bit of ink. Killed enemies drop some too.
- Spikes cost a mask and put you back on safe ground.

### Enemies
- Five weight classes. Tiny and small ones take one arm to pick up, normal ones two,
  large ones three. Huge ones can't be lifted, but four arms stun them.
- Healthy enemies fight your grip and break loose; weaken them first.
- Mite, crawler, waddler (follows you), brute, shellback and leviathan hurt on contact.
- Three have a real attack with a warning, a strike and an opening afterwards:
  - Snapper: a crab that swipes with its big claw.
  - Lancer: a swordfish that aims, locks on and charges. It stuns itself on walls
    and floors.
  - Puffer: a pufferfish that swells into a ball of spikes, then sinks, worn out.
    Bat it into other enemies or bounce off it.
- Pebbles can be thrown or slashed into enemies.

### World
- Two rooms: the reef, which has a spot for every movement trick, and the combat arena.
- Doors between them keep your health and ink. Dying puts you back at the door you
  came through.
- Rooms are painted in the Godot editor with five kinds of tile: solid, slick, plank,
  hook and spikes.

### Interface and settings
- Health, ink and a slot per arm that shows its tool or what it's holding.
- Keyboard and gamepad controls in `settings.cfg`, reloaded in-game with F5.
- Debug keys for switching abilities, showing hitboxes and restarting.

## Changed since the first commit
- Two fixed tentacles plus separate attack and throw keys became four arms with tool
  slots. This replaced the limit of two actions at once.
- Shell shield, tool menu, planted arms, leaning and moving between two surfaces are new.
- Lifting depends on the number of arms, and enemies resist being held.
- Snapper, lancer and puffer are new, as are the arena, the doors and enemy drops.
- Rooms moved from text in the code to tilemaps painted in the editor.

## Tests
- `tests/playtest.tscn` plays through the mechanics: 316 checks, all passing.
- `tests/gates.tscn` covers the doors: 11 checks, all passing.
- `tests/combat_sim.tscn` lets simulated players fight the attacking enemies, for
  tuning. Not run for this summary.

## Not there yet
- Final art (everything is a placeholder) and sound.
- Trinkets for the legs.
- The story, bosses and the Ship area from the design notes.
