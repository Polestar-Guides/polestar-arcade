# Polestar Arcade

Optional games for **Polestar**, loaded on demand when you press Play on a flight:

- **Freedoom Arcade** (by petllama) — a 3-level selection (`E1M1`–`E1M3`, all 5 skill levels) of [Freedoom](https://freedoom.github.io/) Phase 1 running in a Doom-engine window inside WoW.
- **Sky Jewels** (by RikyZ90) — a match-three puzzle game with 60 levels across 6 themed zones, row/column sweeps, bursts, and per-character saved progress.
- **Tetris** (by beemerwt) — a falling-block game with 7-bag randomization, SRS rotation, ghost piece, Next and Hold previews, high score tracking, saved runs, and both keyboard and gamepad support.

**Requires Polestar.** `Polestar_Arcade` declares `## Dependencies: Polestar` and `## LoadOnDemand: 1`, so it uses no memory until you open a game from Polestar.

## Installing

Install **Polestar** first, then install Polestar Arcade in any of these ways:

1. **Polestar Client:** open the **Add-ons** page and install **Polestar Arcade**.
2. **CurseForge:** search for **Polestar Arcade** and install it with the CurseForge app (or unzip the download into `Interface/AddOns/`).
3. **GitHub Releases:** download `Polestar_Arcade-<version>.zip` from the [latest release](https://github.com/Polestar-Guides/polestar-arcade/releases/latest) and unzip it into `World of Warcraft/<flavor>/Interface/AddOns/` so that `Interface/AddOns/Polestar_Arcade/Polestar_Arcade.toc` exists.

Make sure **Polestar Arcade** is enabled in the in-game AddOns list. Because it is load-on-demand, it stays unloaded until you press Play.

## Playing

- **Flight card:** when you take a flight path, Polestar's flight card shows **Play** buttons for the games. Press Play to load Polestar Arcade and open the game.
- **Guide window menu & slash commands:** you can also launch any game at any time from Polestar's guide window menu or with `/polestar arcade`, `/polestar jewels`, or `/polestar tetris`.
- **Safe hand-off:** Polestar automatically puts the active game away before you land, and games pause and close if you enter combat so your controls return to your character.

### Freedoom Arcade

Once Freedoom Arcade has been loaded from Polestar, its window opens with controls captured while shown (close it or press **Esc** to return keyboard focus to WoW). If the standalone Freedoom Arcade addon is installed and enabled, Polestar opens that one instead.

| Action | Keys (QWERTY default) |
|---|---|
| Move | W / S |
| Strafe | A / D |
| Turn | Arrow keys, Q / E, or hold right mouse and drag |
| Fire | Ctrl or left click |
| Use / open | Space or F |
| Weapons | 1 – 7 |
| Walk (always-run is on) | Shift |
| Pause | P |
| Automap | Tab or M (zoom with + / - or mouse wheel) |
| Quick save / load | F6 / F9 |
| Menu | Esc |

When loaded (and when WoW's gamepad UI is not active and no standalone copy claimed them), Freedoom Arcade also registers `/arcade` (and `/freedoom`, `/doom`):

- `/arcade size <400-1600>` — set window width
- `/arcade detail high|low` — switch between 320 and 160 render columns
- `/arcade sens <n>` — set mouse turn speed
- `/arcade run` — toggle always-run
- `/arcade sound` — toggle sound effects
- `/arcade fps` — toggle the FPS counter
- `/arcade warp e1m1 [skill 1-5]` — jump to one of the bundled maps (`E1M1`–`E1M3`)
- `/arcade save` / `/arcade load` — quick save and load (or add `1`–`5` for the five save slots)
- `/arcade keys qwerty|azerty|wow` — choose QWERTY (`WASD`), AZERTY (`ZQSD`), or your WoW movement and action-bar 1–7 bindings
- `/arcade aggro` — toggle automatic save, pause, and close on entering combat (on by default)
- `/arcade minimap` — show or hide the optional minimap button (starts hidden inside Polestar)

Known limitations in Freedoom Arcade: no music, and distant sounds are culled rather than attenuated because WoW does not support per-sound volume.

### Sky Jewels

Click two adjacent jewels to swap them and match three or more in a line. Match 4 in a line for a row or column sweep, or 5 / T / L shapes for a burst; swap a bonus piece to fire it. Each level has a move limit and score, jewel-collection, or bonus objectives. Progress and sound mute state are saved per character.

### Tetris

- **Keyboard:** Arrow keys move (Down soft-drops), **Up** or **X** rotates clockwise, **Z** rotates counter-clockwise, **Space** hard-drops, **C** or **Left Shift** holds, **P** pauses, **N** starts a new game, **Esc** closes.
- **Gamepad:** D-pad moves (Down soft-drops, Up hard-drops), **A** / **B** rotate, **X** hard-drops, **Y** / **LB** hold, **Start** pauses, **RB** closes.

Your current run and best score are saved account-wide.

## How it was made

This project includes code built with AI.

Freedoom Arcade's engine is a port of id Software's `linuxdoom-1.10` to plain Lua 5.1. It uses Lua numbers instead of fixed-point math and renders with standard WoW UI textures:

- **Walls and sky** are one texture strip per screen column.
- **Floors and ceilings** are one strip per horizontal span, with texture coordinates interpolated along the span.
- **Sprites and masked mid-textures** are quads clipped into column runs, each on its own frame level so they sort back to front.

Textures across the addon are packed with lossless RLE TGA compression to keep the install small.

## Building assets

Everything the game needs at runtime is already committed in this repository (`data/`, `maps/`, `tex/`, `snd/`, `games/`), so you do not need to build assets to install or run the addon.

If you want to regenerate the Freedoom assets (`data/`, `maps/`, `tex/`, `snd/`) from upstream sources, you need Python 3, `ffmpeg` (for OGG sound conversion), Freedoom Phase 1 (`freedoom1.wad` 0.13.0), and id Software's `linuxdoom-1.10` source (for the state and thing tables):

```sh
# 1. Fetch Freedoom and id's linuxdoom source
curl -LO https://github.com/freedoom/freedoom/releases/download/v0.13.0/freedoom-0.13.0.zip
unzip freedoom-0.13.0.zip -d wad
git clone https://github.com/id-Software/DOOM.git ref/DOOM

# 2. Convert the WAD into textures (TGA), sounds (OGG), maps, and info tables
python3 tools/build_assets.py wad/freedoom-0.13.0/freedoom1.wad build/FreedoomArcade ref/DOOM/linuxdoom-1.10

# 3. Trim the built assets to the three bundled maps (E1M1-E1M3) and write data/maps.lua
python3 tools/subset.py wad/freedoom-0.13.0/freedoom1.wad build/FreedoomArcade E1M1,E1M2,E1M3

# 4. Copy build/FreedoomArcade/{data,maps,tex,snd} into the repo root
```

`tools/make_logo.py` and `tools/make_avatar.py` remain in `tools/` as the scripts that originally generated the legacy Freedoom Arcade artwork in `curseforge/`.

## Releasing

Releases are automated by `.github/workflows/release.yml`:

1. Update `## Version` in `Polestar_Arcade.toc`.
2. Add a matching `## x.y.z` section to `CHANGELOG.md`.
3. Push a tag `vx.y.z`.

The workflow verifies the version against the tag, syntax-checks all Lua files with `luac5.1 -p`, verifies every file listed in `Polestar_Arcade.toc`, builds `dist/Polestar_Arcade-<version>.zip` and `dist/SHA256SUMS`, publishes the GitHub release, and uploads to CurseForge when `CF_PROJECT_ID` (repository variable) and `CF_API_TOKEN` (repository secret) are configured.

## Credits and licences

See [CREDITS.md](CREDITS.md) for the full breakdown:

- **Freedoom Arcade** by [petllama](https://github.com/petllama/FreedoomArcade), derived from id Software's `linuxdoom-1.10` — licensed under **GPL-2.0-or-later** with petllama's permission ([LICENSE](LICENSE)).
- **Freedoom Phase 1 data** (levels, textures, sprites, sounds) by the [Freedoom project](https://freedoom.github.io/) — licensed under **BSD-3-Clause** ([FREEDOOM-COPYING.txt](FREEDOOM-COPYING.txt), contributors in [FREEDOOM-CREDITS.txt](FREEDOOM-CREDITS.txt)).
- **Sky Jewels** by RikyZ90 — licensed under **GPL-3.0-only** ([games/skyjewels/CREDITS.md](games/skyjewels/CREDITS.md)).
- **Tetris** by beemerwt — licensed under **GPL-3.0-only** ([games/tetris/LICENSE](games/tetris/LICENSE)).

Doom is a trademark of id Software. This project is not affiliated with or endorsed by id Software, Bethesda, or Blizzard.

## Reporting bugs

Report bugs or issues on the [GitHub issue tracker](https://github.com/Polestar-Guides/polestar-arcade/issues) or in Polestar's Discord: https://discord.gg/polestar.
