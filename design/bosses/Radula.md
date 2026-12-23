---
tags: [boss]
---
[[Clara-Marie]]'s sister, and the strongest one. The first boss of the game, but you don't have to fight her. She stands at [[The mouth of the cave]] and doesn't let you out: she thinks you're too weak, and wants to protect you.

- **Named after** the toothed tongue octopuses and snails have.
- A bit bigger than you, and faster. All eight arms. She climbs walls and the ceiling with several of them at once, like you do with the [[Suckers]].

# What can happen
```mermaid
graph TD
  stop["You're too weak. Stay inside."] -- agree --> stay[You stay, and can talk to her again]
  stay -- "changed your mind" --> test
  stop -- disagree --> test[The test]
  test -- lose --> save[You wake up in the save hole right there]
  test -- win --> free["Okay, I believe you. The way out is open"]
  free -- "hit her" --> fury[Furious]
  fury -- lose --> out[She throws you out into the reef, one heart left]
  fury -- win --> hurt[Badly hurt, one arm less]
  hurt -- "hit her again" --> dead[Dead]
  hurt -- leave --> grudge[Against you from now on]
```

| | Now | Later |
|---|---|---|
| **You stay inside** | nothing yet | a small upgrade somewhere in the cave, and a bit of a hassle to get |
| **You win** | she walks around the same way as in the fight, but does nothing and touching her doesn't hurt | |
| **She throws you out** | she hopes you die out there, and regrets that she tried to help you. After that she's gone | does she come back? |
| **You win against her fury** | your last hit takes off one of her [[Tentacles\|tentacles]]. Pull it in, and it's in [[The bag]] | what is it good for? |
| **You leave her lying there** | she's gone, and the game remembers it | she acts against you |
| **You kill her** | gone for good | [[Siblings]] hear about it? |

# The test
100 health, a slash does 4. She's **careful** at first: keeps away from you, takes her time. Below half she's **aggressive**: comes after you, attacks faster, slaps twice. Her attacks are slow and easy to see coming, but there's little time between them.

| Attack | What you see | What to do |
|---|---|---|
| **Grab** | two arms coil back, a dashed line points at you | jump over the first one, best toward her. The second goes where you just were, so keep moving. Caught: 1 heart, and you're stuck |
| ...caught | the key of your [[Slash]] above your head | **press it within a second**. Too slow, and she slams you into the wall for another heart. Without a slash, struggle: five presses of anything |
| **Slap** | four arms go up on the side away from you | far away from her, or behind her |

- After each attack she needs a moment, and touching her doesn't hurt: that's when to hit. Four hits, and she gets away.
- **[[Pebbles and rocks|Rocks]]:** she catches what you throw while she isn't attacking, and throws it right back at you. A dashed line shows where. During her pause it hits.
- Cutting yourself loose hurts her too.

Meant to be well beatable. Won by bots with the slash, three hearts and no rocks, in about a minute:

| Player | Reacts in | Misreads | Wins |
|---|---|---|---|
| new | 0.45 s | 1 attack in 3 | 12 of 14 |
| average | 0.35 s | 1 in 6 | 8 of 8 |

They always know what an attack does, so somebody who sees her for the first time will lose more often. Most hits are from the grab.

# Furious
You only get this fight once, so it's meant to be won on the first try if you play well. 170 health. She eases into it:
1. The **grab** and the **slap** you already know.
2. Each new attack **once**, slower than later and with longer breaks: whirl, pound, web, ink.
3. After that all six in any order, and a bit faster below half health.

| New attack | What to do |
|---|---|
| **Whirl:** she rolls along the floor, up the walls and across the ceiling | jump over her |
| **Web:** hangs in the middle and shoots out all eight arms | stand between two lines |
| **Ink:** a fan of five blobs, twice | through the gaps |
| **Pound:** drops on you from the ceiling, waves run along the floor | get out from under her, then jump |

Bots on their first try, who get every third new attack wrong while she shows them:

| Player | Reacts in | Misreads | Wins |
|---|---|---|---|
| new | 0.45 s | 1 attack in 3 | 1 of 10 |
| average | 0.35 s | 1 in 6 | 3 of 10 |
| good | 0.27 s | 1 in 14 | 18 of 20, in about a minute and a half |

Dodge toward her, and use every break for a slash or two. How long the breaks are makes the biggest difference.

# Placeholders
Everything she says, and her looks.

# Open
- What does staying inside get you, and where is it?
- Does she treat you differently if you made it out before most of your [[Siblings]]? The game already knows.
