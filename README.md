# Tower of Duels

A Roblox action MMORPG-lite, in development. You climb a tower, every floor ends in a boss, and the weapon you hold decides how you fight.

![Calvera rears up between ice pillars while her breath sweeps the arena](images/boss-calvera.png)

*Calvera, the Whiteout Wyrm. Hide behind the ice before she breathes.*

This repository is a showcase: pictures, clips, a few code samples and how the game is put together. The full source is private.

## Weapons

Each weapon has its own combo, three abilities and animations, and each weapon family has its own resource to manage.

![The five weapons side by side](images/weapons.png)

| | |
|---|---|
| ![Sunmane's small sun hanging over a training dummy](images/sunmane.png) | ![Glowing roots bursting out of the ground around a pack of boars](images/rootbreaker.png) |
| **Sunmane:** throw a small sun, then fight around it. | **Rootbreaker:** the ground answers with roots and thorns. |
| ![The Greataxe drawing a full ring of fire, seen from above](images/greataxe.png) | ![Purple blade trails around a training dummy](images/twin-knives.png) |
| **Greataxe:** build Rage, then spin. | **Twin Knives:** stack Marks and burst them. |

**Clips:** [the Longsword's combo](clips/longsword-combo.mp4) · [its animation on its own](clips/combo-animation.mp4) · [an enemy dissolving](clips/enemy-dissolve.mp4)

## The climb

![Three areas: green highlands, golden autumn fields and a snowy pass](images/biomes.png)

Floors move from highland forest to autumn fields to snow. Weapons are the loot: beat a boss and a chest opens in front of you.

![A chest opens and a greataxe rises out of a beam of light](images/weapon-chest.png)

## Mastery

Using a weapon ranks it up and unlocks perks, and every perk can be switched off if you prefer the original move.

![Design picture of the mastery screen with a golden sword and three perks](images/mastery-design.png)

*Design picture for the mastery screen.*

## How it's built

- **The server decides.** Hits are detected on your screen so they feel instant. The server then checks range, timing and cooldowns before any damage counts. Enemies, loot and saving run on the server only.
- **Rules are kept apart from Roblox.** Combat maths, loot rolls and boss decisions are plain functions with no engine calls, so automated tests can run them in seconds without opening Studio.
- **Tuning is data.** Weapons, enemies, bosses and floors are tables, so balancing rarely means touching a system.
- **Art comes from a pipeline.** Models and animations are made in Blender with Python scripts, then exported and set up for the game.
- **Everything is checked.** Strict types, linting, formatting and tests run before a change ships.

**Tools:** Luau, Rojo, Zap (networking), ProfileStore (saving), Lune (tests), StyLua, Selene, Blender. Made by a solo developer.

## Code samples

| File | What it shows |
|---|---|
| [`SlashArc.luau`](samples/src/SlashArc.luau) | Turns a sword swing's few sampled positions into a smooth curved trail |
| [`MasteryScreen.luau`](samples/src/MasteryScreen.luau) | The small maths behind the mastery screen |
| [`MasteryScreenUI.luau`](samples/src/MasteryScreenUI.luau) | The screen itself. For reading only: it needs the rest of the game to run |

The first two have tests. With [Rokit](https://github.com/rojo-rbx/rokit) installed, run this inside `samples`:

```
rokit install
lune run test
```

No output means every test passed.

## License

All rights reserved. You're welcome to look around and link here, but please don't reuse the code or art. See [LICENSE.txt](LICENSE.txt).
