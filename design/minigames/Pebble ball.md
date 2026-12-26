---
tags: [minigame]
---
Basketball against [[Pia]], on [[Pia's court]]. One ball, two baskets: yours is the one on the right.

# Before the first game
[[Pia]] makes you throw three on your own first, so you know what the ball is like: one from anywhere, one from behind the hoop, one from behind the line. After six tries any basket will do. Then she explains the rest. This also happens once in a save where you've already played.

# Rules
- Whoever gets to 11 first wins. The ball has to go in from above.
- **The hoops float**, with room behind them: you can throw from both sides. Nothing pulls the ball in.
- **2 points**, or **3** if you throw from behind the line. Carrying the ball down through the ring counts too.
- **You can move with the ball for 0.65 seconds**, Pia too. Then it flies as far as you've wound up, or slips away. Standing still on the floor stops the clock: the ring around the ball is red while it runs and pale while it doesn't.
- **The clock only starts anew once the ball has been on the floor**, or when the other one gets it. You can have your own throw back at once, but throwing it up and catching it doesn't give you more time. When your time is up you can't have it at all before it has touched the floor: it looks faded until then.
- After a basket, the ball goes to whoever it was scored against. Reach for it when it's hers, and Pia tells you off.
- During a game you can't leave or talk to Pia.

# How to play
- **Keep the button down as you catch the ball:** you're winding up at once. Three clicks to a full throw (0.36 seconds), let go to throw. A tap is a short throw. Dots show where it will fly. See [[Tentacles]].
- **Dribble:** hold down and the button. The ball goes down and up again for as long as you hold them, standing or running, and each time you have a fresh clock. While it's off your arm, Pia can take it.
- **A loose ball is easy to grab:** your arm finds it on any side of you, three times as fast as anything else. Taking it from Pia needs aiming.
- **Stand still to aim**, but not for long: Pia comes, and takes the ball if her claw gets to it for a moment.
- Too far away? Throw it ahead of yourself, and run after it.
- It bounces, never breaks, and hurts nobody.
- **Taking it from her:** after a blink (0.1 seconds, the same for both) you can grab it, until she throws.

# How Pia plays
She has nothing you don't have: as fast as you with two arms planted, jumps as high, winds up as long, throws no harder, and reaches less far. `court_test` checks that. What she has is a plan.
- **She dribbles**, and throws the ball past you or over you and runs after it.
- **She goes for the ball while you dribble**, and jumps in between when you're about to catch it.
- **She lets her passes touch the floor** when her time runs low, and rather throws than run out of it.
- **She gets impatient:** the longer she has the ball, the more she dares. So standing under her hoop doesn't stop her for good.
- **She waits for you to jump.** If you're ready to jump in front of her, she holds on to the ball, and goes when you have.
- She looks for the throw you can't get to, from either side of the hoop. With nobody near she slams it.
- She goes after your throws right up to the hoop, also into the corners.
- **She shows off** when you're far away: no-look throws, very high ones, or she plays with the ball.

# What it costs and pays
Playing is free. Your first win pays 33 [[Pearls]], after that it pays nothing.

# How good she is
She gets better every time you win, twice. Her speed, jump and arms stay the same. She sees things sooner, throws better, takes the ball quicker, waits longer for your mistake and is tricked less often. What used to be her third level is easier than her second one now, and the third should be almost impossible.

The bots: the best two of them win about one game in nine against the third level, the other two none. See [[Testing]].

What Pia says is a placeholder, at the top of `levels/court.gd`. How good she is: `SKILLS` in `world/pia.gd`.

See also: [[Hoop game]]
