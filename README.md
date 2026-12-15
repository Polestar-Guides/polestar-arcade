# Polestar Arcade

**Four games to play on a long flight in World of Warcraft: Forever.** Freedoom Arcade, Sky Jewels, Tetris and Deep Driller, built into [Polestar](https://github.com/Polestar-Guides/polestar)'s flight timer. Take off, pick a game, and Polestar puts it away before you land.

![Polestar's flight timer asking "Play a game while you fly?" with a button for each game](docs/flight-card.png)

Polestar Arcade is an optional addon for Polestar. Polestar is a free leveling guide for WoW: Forever. Polestar needs nothing from this addon. Install it only if you want the games.

## The games

### Freedoom Arcade, by petllama

![Freedoom Arcade's window in WoW: a corridor of E1M1 with the pistol raised and Doom's status bar](docs/freedoom-arcade.png)

The original Doom engine, running in a window inside WoW. petllama ported id Software's engine to plain Lua and draws it with the game's own textures, wall strip by wall strip. It plays three levels of [Freedoom](https://freedoom.github.io/) Phase 1 (E1M1 to E1M3) on any of the five skill levels, with a quick save and five save slots.

### Sky Jewels, by RikyZ90

![Sky Jewels' board in the Nightbloom Glade: a seven by seven grid of jewels, leaves and stars](docs/sky-jewels.png)

A match-three puzzle across 60 levels in six zones: Nightbloom Glade, Sunstone Canyon, Frostglass Peaks, Emberforge, Stormspire Isles and the Astral Sanctum. Swap two neighbours to line up three or more.
- Four in a line becomes a sweep that clears its row or column.
- Five, or a T or L shape, becomes a burst.
- Each level has a move limit and a goal: a score, a number of one jewel, or bonuses to fire.

Your level is saved per character.

### Tetris, by beemerwt

![Tetris mid-game: a stack of coloured blocks, with the score, next piece and hold box beside the well](docs/tetris.png)

Falling blocks, the modern way: a ghost piece, Next and Hold, wall kicks, combos and back-to-back bonuses. It speeds up every ten lines. Tetris also plays with a gamepad. Your run and your best score are kept for the whole account, so you can carry on with another character on the next flight.

### Deep Driller, by hologramm0220

![Deep Driller's window: the driller in a tunnel 400 m down, where the sandstone turns to grey stone, with its fuel, hull and cargo beside the claim](docs/deep-driller.png)

A digging game. Drive your driller into the ground and drill for coal, copper, tin, iron, silver, gold, moonstone, star sapphire and dragon glass. Sell the ore at the station on the surface, refuel, repair, and upgrade the drill, hull, fuel tank, cargo bay and thruster. Watch out for lava, gas pockets and hard landings, and keep enough fuel to get back up. Deep under the claim lies the Ember Heart: bring it up to win. Your run is kept for the whole account.

## Install

Install [Polestar](https://github.com/Polestar-Guides/polestar) first. Then get Polestar Arcade one of three ways:

- **Polestar Client:** open the **Add-ons** page and install **Polestar Arcade**. The Client keeps it up to date.
- **CurseForge:** search for **Polestar Arcade**.
- **By hand:** download `Polestar_Arcade-<version>.zip` from the [latest release](https://github.com/Polestar-Guides/polestar-arcade/releases/latest). Unzip it into `World of Warcraft/_forever_/Interface/AddOns/`, so that `AddOns/Polestar_Arcade/Polestar_Arcade.toc` exists.

Then restart the game; a `/reload` doesn't pick up a new addon folder. Leave **Polestar Arcade** ticked in the AddOns list. It loads only when you first press Play, so it uses no memory until then.

## Playing

**On a flight.** When a flight has at least a minute left, a card under Polestar's flight timer asks **"Play a game while you fly?"** with a button for each game. Press one to play it. **Not now** leaves a small **Play** row under the timer for the rest of the flight. **Don't ask again** stops the card.

**Any time.** Open a game from the guide window's menu, or type:

| Command | Opens |
|---|---|
| `/polestar arcade` | Freedoom Arcade |
| `/polestar jewels` | Sky Jewels |
| `/polestar tetris` | Tetris |
| `/polestar drill` | Deep Driller |

**When you land.** Ten seconds before the flight ends, the game is saved, paused and closed, so your keys are your character's again. A fight or a loading screen does the same. Chat tells you how to carry on.

**Which game the card offers first** is under Polestar's settings, **Integrations > Flight arcade**. Choose **None** there to switch the card off.

**With a gamepad.** When the game's gamepad interface is on, the card offers Tetris only. Freedoom Arcade, Sky Jewels and Deep Driller play with the keyboard and mouse.

## Controls

**Freedoom Arcade** (QWERTY; AZERTY and your own WoW bindings are one command away)

| Action | Keys |
|---|---|
| Move and strafe | W A S D |
| Turn | Q / E, ← / →, or hold the right mouse button and drag |
| Fire | Ctrl or left click |
| Use, open doors | Space or F |
| Weapons | 1 to 7 |
| Walk (you run by default) | Shift |
| Map | Tab or M |
| Quick save / quick load | F6 / F9 |
| Pause / menu | P / Esc |

Once it's loaded, `/arcade` gives more options:
- `/arcade keys qwerty`, `/arcade keys azerty` or `/arcade keys wow`
- `/arcade size <400-1600>` for the window width
- `/arcade detail low` for older PCs
- `/arcade sens <n>` for mouse speed
- `/arcade warp e1m2 3` to start any level at any skill
- `/arcade save 1` to `/arcade save 5`, and `/arcade load 1` to `/arcade load 5`, for the save slots

**Sky Jewels:** click a jewel, then a neighbour to swap them. The ↻ button retries the level, and the sound button mutes it.

**Tetris**

| Action | Keyboard | Gamepad |
|---|---|---|
| Move, soft drop | Arrow keys | D-pad |
| Rotate | X or Up / Z | A / B |
| Hard drop | Space | X |
| Hold | C or Left Shift | Y or LB |
| Pause | P | Start |
| New game | N | |
| Close | Esc | RB |

**Deep Driller**

| Action | Keys |
|---|---|
| Drive, drill | Arrow keys or A S D |
| Thrust up | Up, W or Space |
| Station (shop) | E, when parked on it |
| Recall rune, repair kit, fuel can, blasting charge | 1 to 4 |
| Pause | P |
| Close | Esc |
| Window size | Ctrl + mouse wheel |

## Credits and licences

- **Freedoom Arcade** is [petllama's](https://github.com/petllama/FreedoomArcade) Doom engine port, included with petllama's permission under the GNU GPL, version 2 or later (`LICENSE`). If you have petllama's own Freedoom Arcade addon installed and turned on, Polestar plays that copy instead.
- **Freedoom**'s levels, art and sounds are by the [Freedoom project](https://freedoom.github.io/) under a BSD licence (`FREEDOOM-COPYING.txt`, `FREEDOOM-CREDITS.txt`).
- **Sky Jewels** is by RikyZ90, under the GNU GPL, version 3 (`games/skyjewels/CREDITS.md`, with how its art and sounds were made).
- **Tetris** is by beemerwt, under the GNU GPL, version 3 (`games/tetris/LICENSE`).
- **Deep Driller** is by hologramm0220, under the GNU GPL, version 3 (`games/driller/CREDITS.md`). It is drawn with plain textures and ships no media files.

Much of this was made with AI. Claude (Opus 5.5) wrote Freedoom Arcade's engine port and helped write Deep Driller, and Sky Jewels' jewels and backdrops were made with OpenAI ImageGen.

## Bugs and ideas

Open an [issue](https://github.com/Polestar-Guides/polestar-arcade/issues), or tell us on [Polestar's Discord](https://discord.gg/polestar).

## For developers

The addon is this repository's root: `Polestar_Arcade.toc`, the Freedoom engine in `src/` with its data in `data/`, `maps/`, `tex/` and `snd/`, and the other games in `games/`. Polestar includes this repository as a submodule at `addon/Polestar_Arcade`, so Polestar's own tests run the games against the Polestar they ship with.

- **Checks:** every push runs `luac5.1 -p` on all Lua files, checks that every file the TOC lists exists, and test-builds the zip (`.github/workflows/ci.yml`).
- **Releases:** set `## Version` in the TOC, add that version's section to `CHANGELOG.md`, and push the tag `v<version>`. `.github/workflows/release.yml` builds `Polestar_Arcade-<version>.zip` with its `SHA256SUMS` and publishes the GitHub release. It also uploads to CurseForge when the `CF_API_TOKEN` secret and the `CF_PROJECT_ID` variable are set.
- **Rebuilding Freedoom's assets** is only needed to change the levels. Everything the game needs is committed. The Python scripts in `tools/` (`build_assets.py`, then `subset.py`) turn Freedoom Phase 1's `freedoom1.wad` (0.13.0) and id Software's `linuxdoom-1.10` tables into `data/`, `maps/`, `tex/` and `snd/`.
