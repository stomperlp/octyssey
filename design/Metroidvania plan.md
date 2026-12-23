# Metroidvania plan

What other games do, what we take from it, and how our abilities could open up the
world. The first part is research, the rest is a proposal to argue with.

# What we take from other games

**1. Gate with what the octopus can do, not with keys.** A lock should be a thing in
the world that one of your abilities happens to solve [1]. We have no keycards, and
shouldn't get any.

**2. Show the lock before the key.** Places are visible but out of reach, so a new
ability makes you think back over every room you've seen [1][2]. The nook in [[The reef|the reef]]
works like that: you can see into it long before you can get in.

**3. Every ability needs a second job.** What separates the genre from "find the blue
key" is that abilities change how you play everywhere, not just at their own locks [1].
Rule for us: an ability only goes in if it does something for getting around, something
in a fight, and combines with at least one other.

**4. Two or three places to go at any time** after the opening [1].

**5. Trap the player to teach, and leave a back door otherwise.** Super Metroid closes
the way behind you until you've understood the new thing, but always leaves a way out
when you just went the wrong way [2]. [[Kresnek's den]] shuts its way out, but dying
puts you back at your [[Save holes|save hole]].

**6. Coming back has to be worth it.** Walking through old rooms for a small health
bonus feels like a chore [1]. Put new rooms, shortcuts or abilities behind old locks.

**7. Movement comes first, and takes longest.** On Ori, the controls were tuned for "an
ungodly amount of time". They blocked out rooms with plain shapes, played them, and
only then made art [3]. They also checked every enemy against every one of Ori's moves,
and called that the hardest part. We have a lot of moves, so this will bite us too.

**8. Bosses: say what's coming, then leave an opening.** Every attack announces itself,
so you know why you got hit [4]. The recovery after it is your chance to hit or heal,
and healing costs the same thing attacking gives you [5]. Later phases get faster or
denser, not more random [4]. In Hollow Knight, enough hits stagger most bosses, which
gives you a moment to heal [6].

How [[Kresnek the Devourer|the eel]] measures up: it has clear warnings, openings, and a faster second phase.
It hides its aim line in that phase, so the glint has to be enough. It has no stagger.
If the fight feels like it never lets you breathe, that's the first thing to try.

# What we have, and what it could open

"Hard" locks need the ability. "Soft" ones are only much easier with it, and a good
player can get past without. Soft locks are where speedrunners live: keep them.

| Ability | Opens (hard) | Helps with (soft) | In a fight |
|---|---|---|---|
| **[[Tentacles]]** (start) | ring swings, levers and lids to pull | reaching ledges | grab, throw, eat |
| **[[Slash]]** (first weapon) | kelp curtains, webs, ropes holding things up | pits, by bouncing off spikes | damage, ink |
| **[[Suckers]]** (cling) | tall bare shafts | nearly everything vertical | get off the floor |
| **[[Ink dash]]** | long gaps, closing gates, currents | dodging | dodge |
| **[[Float]]** | updrafts, very wide pits | precise landings | wait out ground attacks |
| **[[Squeeze]]** (new) | rooms with no other entrance | shortcuts between far places | get behind a boss, at a risk |
| **[[Shell shield]]** | falling rubble, spitting vents, jets | any crowded room | block and daze |

Not abilities, but good locks because they're about knowing or having enough arms:

- **Two free arms:** [[Slick walls|slick walls]]. A tool in the slot means one arm less, so your
  loadout is part of the puzzle.
- **Three free arms:** lifting something [[Weight classes|large]] off a passage. Same idea, stronger.
- **Something to throw:** a rock from here breaks a [[Breakable walls|wall]] over there. You have to
  carry it, which slows you and takes an arm.
- **Something that floats:** carry a [[Puffer|pufferfish]] to sink slower. A float before you have
  Float.
- **Something to eat:** a guard fish that only moves aside for food.

Pairs worth building a room around:

- Squeeze, then dash out of the hole across a gap.
- Float over a vent with the shield held under you.
- Bounce off a pufferfish into a hole in the ceiling.
- Swing from a ring, let go, stick to a slick wall with two arms.

# How abilities are gained

It's all one system. `Abilities` and `Tools` (see [[Abilities]] and [[Tools]]) list what exists, and `Game` knows what
you own. A pickup in the world, a boss, or later a shop or a story moment all end in
`Game.unlock()`.

Four ways to hand them out, from rare to common:

1. **Bosses** give what they fought with. The eel leaves Squeeze behind when it flees.
2. **Places** give what you need to get out of them again (lesson 5).
3. **Characters** give tools. Fits "crafty": bring them parts.
4. **Growing.** The [[Theme|theme]] says the octopus grows. More arm slots, or the four legs for
   trinkets, could come with size instead of being found.

# An order to try

```
Mother's Cave: two bare arms
   |
  first weapon: the slash, at the rock bench
   |
  the way out: three waves, then Suckers behind a hollow wall
   |
  reef ----- Ink dash (past the spike pit, by bouncing)
   |           \----- Float (upper path: Suckers + Ink dash)
   |
  combat room --- eel ----- Squeeze
                              \--- the nook in the reef ----- Shield
                              \--- tunnels: start, upper path, arena
```

All of it is built. The eel
can be fought right away or after everything else, so there's a real choice. In bot
fights the shield helped most against it, which is why it comes after.

# Next

- **Where the save holes go.** There are five [[Save holes|so far]]: near the
  end of [[Mother's Cave]], at both ends of the reef, next to [[Shelby]], and right before the eel. How far apart they are decides how much a mistake costs.
- **One more use for each lock.** Nothing in the reef needs Float or the shield yet.
- **A map.** Not needed for seven [[Rooms|rooms]], but decide early whether it's found or drawn.

# Sources

I read 1, 3, 4 and 5 in full. Of 2 I read the first half and a summary of the rest. For
6 I only saw search excerpts.

1. [Making Sense of Metroidvania Game Design](https://www.gamedeveloper.com/design/making-sense-of-metroidvania-game-design), Josh Bycer
2. [The Invisible Hand of Super Metroid](https://gamedeveloper.com/design/the-invisible-hand-of-super-metroid), Hugo Bille
3. [Q&A: Designing Ori and the Will of the Wisps](https://www.gamedeveloper.com/design/q-a-designing-the-gorgeous-metroidvania-i-ori-and-the-will-of-the-wisps-i-), John Harris
4. [Boss phases: readable, learnable, beatable](https://molbv.github.io/blog/2025-07-08-boss-phases.html), the Aviar developers
5. [Hollow Knight: patterns](https://saschb2b.github.io/game-mechanics/games/hollow-knight/patterns), a fan analysis
6. [Hollow Knight wiki: combat](https://hollowknight.wiki/w/Combat_(Hollow_Knight))

---

# In the game so far
*Where the game stands on the plan above.*

- **The order:** as drawn, with [[Radula]] between [[The way out]] and [[The reef]]. She's the first boss, and leaves nothing that opens anything.
- **Rooms:** eight, see [[Rooms]].
- **[[Save holes]]:** seven big ones. In [[Mother's Cave]], before [[Radula]], three in the reef, next to [[Shelby]], and right before the eel.
- **The map:** drawn as you explore, not found. See [[The map]].
- **More uses for the locks:** [[The way out]] has a den for [[Squeeze]], a wide cave for [[Float]] or the [[Ink dash]], and a low passage for the Ink dash. Nothing needs the [[Shell shield]].
- **Creatures as locks:** a [[Manta ray]] to ride is in [[The reef]]. A [[Mantis shrimp]] that opens walls and an [[Anemone]] to bounce on can be tried out: [[Creature ideas]].
- **[[Currents]]:** built, for trying out. Strong ones take the [[Fast fall]], weak ones going up take [[Float]]. The [[Ink dash]] doesn't get you through. No room of the world has one yet.
- **Growing:** not built. The third and fourth arm are in no room yet, see [[More arms]].
- **Characters giving tools:** none does yet. The [[Slash]] is made at the [[Rock bench]].
