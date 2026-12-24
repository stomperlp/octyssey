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
  test -- lose --> save[You wake up in the save hole right there, and can try again]
  test -- win --> free["Okay, I believe you. The way out is open"]
  free -- "hit her" --> fury[Furious]
  fury -- lose --> out[She throws you out into the reef, one heart left]
  fury -- win --> hurt[Badly hurt, one arm less]
  hurt -- "hit her again" --> dead[Dead]
  hurt -- leave --> grudge[Against you from now on]
```

| | In the game | Open |
|---|---|---|
| **You stay inside** | she tells you about the [[Scrap metal]] at the top of [[The way out]]. Carry it all the way back down to the [[Rock bench]], and your [[Slash]] gets better | |
| **You win** | she walks around the same way as in the fight, but does nothing and touching her doesn't hurt. Come close and she stops: talk to her, and she tells you to go already | |
| **She throws you out** | she hopes you die out there, and regrets that she tried to help you. After that she's gone | does she come back? |
| **You win against her fury** | your last hit takes off one of her [[Tentacles\|tentacles]]. Pull it in, and it's in [[The bag]] | what is it good for? |
| **You leave her lying there** | she's gone, and the game remembers it | she acts against you |
| **You kill her** | gone for good | [[Siblings]] hear about it? |

Whatever is decided with her is saved at once, and the game also saves right before the test: see [[Saving]].

# The test
100 health, a [[Slash]] does 4, or 5 once you've made it better. She's **careful** at first: keeps away from you, takes her time. Below half she's **aggressive**: comes after you, attacks faster, slaps twice, and the dashed line only shows once she has picked her aim. Her attacks are easy to see coming, but there's little time between them.

| Attack    | What you see                                    | What to do                                                                                                                                     |
| --------- | ----------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------- |
| **Grab**  | two arms coil back, a dashed line points at you | jump over the first one, best toward her. The second goes where you just were, so keep moving. Caught: 1 heart, and you're stuck               |
| ...caught | the key of your [[Slash]] above your head       | **press it within a second**. Too slow, and she slams you into the wall for another heart. Without a slash, struggle: five presses of anything |
| **Slap**  | four arms go up on the side away from you       | far away from her, or behind her                                                                                                               |
|           |                                                 |                                                                                                                                                |

- After each attack she needs a moment, and touching her doesn't hurt: that's when to hit. Four hits, and she gets away.
- **[[Pebbles and rocks|Rocks]]:** she catches what you throw while she isn't attacking, and throws it right back at you. A dashed line shows where. During her pause it hits. [[Slash]] a rock back and it's yours: it can't hurt you, even if she still held it.
- Cutting yourself loose hurts her too.
- Her arms hit exactly where you see them, the slap too. F6 shows it.

Meant to be well beatable. Won by bots with the slash, three hearts and no rocks, in a bit less than a minute:

| Player | Reacts in | Misreads | Wins |
|---|---|---|---|
| new | 0.45 s | 1 attack in 3 | 19 of 24 |
| average | 0.35 s | 1 in 6 | 21 of 24 |

They always know what an attack does, so somebody who sees her for the first time will lose more often. Most hits are from the grab.

# Furious
You only get this fight once, so it's meant to be won on the first try if you play well. 170 health. She eases into it:
1. The **grab** and the **slap** you already know. But the grab has **three** arms, and the third goes where you just were too.
2. Each new attack **once**, slower than later and with longer breaks: pound, then web.
3. After that all four in any order. Below half health a bit faster, with two slaps and two webs in a row.

| New attack | What to do |
|---|---|
| **Web:** hangs in the middle and shoots out all eight arms | stand between two lines. The second web is turned a little |
| **Pound:** drops on you from the ceiling, waves run along the floor | get out from under her, then jump. The waves run both ways |

Three arms only for the grab: the slap has four, the web all eight. She catches [[Pebbles and rocks|rocks]] in this fight too, but only drops them.

Bots on their first try, who get every third new attack wrong while she shows them:

| Player | Reacts in | Misreads | Wins |
|---|---|---|---|
| new | 0.45 s | 1 attack in 3 | 10 of 24 |
| average | 0.35 s | 1 in 6 | 18 of 24 |
| good | 0.27 s | 1 in 14 | 17 of 24 |

That takes them about a minute. How to run the bots: [[Testing]].

Dodge toward her, and use every break for a slash or two. How long the breaks are makes the biggest difference.

# Placeholders
Everything she says, and her looks.

# Open
- Does she treat you differently if you made it out before most of your [[Siblings]]? The game already knows.
