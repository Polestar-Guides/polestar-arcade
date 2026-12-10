# The CurseForge kit

Everything the Polestar Arcade project on CurseForge needs, in one folder.

| File | What it is |
|---|---|
| [description.html](description.html) | The project description, for CurseForge's WYSIWYG editor: paste it whole into its HTML source view |
| [description.md](description.md) | The same text for the Markdown editor, if the HTML one is ever unusable |
| `images/avatar-400.png` | The project avatar, at the 400x400 CurseForge asks for. `images/avatar-1024.png` is the large copy. |
| `media/banner.png` | The banner at the top of the description (1672x418, shown at 836x209) |
| `media/*.png`, `media/*.jpg` | The description's pictures |
| `gallery/*.jpg` | The gallery: six 1920x1080 pictures, uploaded by hand (titles below) |
| `shots/*.png` | The game renders the art is made from: the real addon in Polestar's Feature Studio |
| `src/*.svg` | The avatar and the banner as SVG, with their words as outlines |
| [brand.js](brand.js) | Draws the avatar, the banner and the gallery from `shots/` (see "Redrawing the art") |

The description's images load from `main` on GitHub (`https://raw.githubusercontent.com/Polestar-Guides/polestar-arcade/main/curseforge/...`), so they show once this folder is on `main`. CurseForge doesn't allow links to downloads hosted elsewhere, so the description links to the source repository, never to its releases.

The look is Polestar's own: its night sky, the gold of its emblem, and Cinzel and Marcellus for the words. The mark is a gold gamepad with Polestar's four-point star at its centre.

## Summary

For the project's summary field (plain text, at most 150 characters; this one is 142):

```text
Freedoom Arcade, Sky Jewels and Tetris for Polestar: three games to play on a long flight in WoW: Forever, saved and put away before you land.
```

## Project settings

- [ ] **Name:** Polestar Arcade
- [ ] **Slug:** `polestar-arcade` (if it's taken, `polestar-arcade-games`)
- [ ] **Summary:** the text above
- [ ] **Description:** [description.html](description.html), pasted whole into the WYSIWYG editor's HTML source view
- [ ] **Avatar:** `images/avatar-400.png`
- [ ] **Categories:** Minigames (primary)
- [ ] **Game flavour and version:** Forever, 1.60.1
- [ ] **Licence:** GNU General Public License version 3 (GPL-3.0). Freedoom Arcade's code is GPL-2.0-or-later and Freedoom's data is BSD; both can be distributed under GPL-3.0, and the zip carries every licence file.
- [ ] **Source URL:** https://github.com/Polestar-Guides/polestar-arcade
- [ ] **Issues URL:** https://github.com/Polestar-Guides/polestar-arcade/issues
- [ ] **Discord** (if the form has a field for it): https://discord.gg/polestar
- [ ] **Donation:** Ko-fi, `0xfitz` (https://ko-fi.com/0xfitz), as Polestar
- [ ] **Experimental:** off, so the project syncs to the CurseForge app
- [ ] **Allow comments:** on
- [ ] **Relations:** Polestar (`polestar`) as a **Required Dependency**. The CurseForge app then installs Polestar with it, and Polestar's page lists Polestar Arcade among the projects that use it.

## The first file

Either way, the file is `Polestar_Arcade-<version>.zip`, holding one `Polestar_Arcade` folder.

**Automatically (once the project exists):**
1. In this repository's GitHub settings, add the secret `CF_API_TOKEN`: a CurseForge API token from https://authors.curseforge.com/#/settings/api-tokens.
2. Add the variable `CF_PROJECT_ID`: the project's number, on its CurseForge overview page.
3. Push the tag `v0.5.0` (`git tag v0.5.0 && git push origin v0.5.0`). `.github/workflows/release.yml` builds the zip, publishes the GitHub release and uploads the same zip to CurseForge, with that version's CHANGELOG section as its changelog.

**By hand**, if the workflow's upload is off:
- **File:** `Polestar_Arcade-0.5.0.zip` from the GitHub release (or `python3 .github/scripts/package.py` locally, into `dist/`)
- **Display name:** `Polestar Arcade 0.5.0`
- **Release type:** Release. CurseForge lists a project in its app only once it has a Release file.
- **Game version:** Forever 1.60.1
- **Changelog** (Markdown):

```markdown
- Polestar Arcade is now its own addon, released here, on GitHub and in Polestar Client's Add-ons page. Polestar 0.5 no longer includes it, so install Polestar Arcade if you play the games.
- The games are unchanged. Their textures are packed losslessly and take less disk space.
```

- **Relations:** Polestar, Required Dependency (it also sits on the project)

## The gallery

Upload the files in `gallery/` in this order, each with its title and description. `01-featured.jpg` is the featured one, used as the project's thumbnail.

| File | Title | Description |
|---|---|---|
| `01-featured.jpg` | Polestar Arcade | Freedoom Arcade, Sky Jewels and Tetris, three games to play on a long flight in WoW: Forever. |
| `02-on-a-flight.jpg` | Games for the long flights | With a minute or more of flight left, Polestar asks if you want to play. Ten seconds before you land, the game is saved and put away. |
| `03-freedoom-arcade.jpg` | Freedoom Arcade | petllama's port of the Doom engine, in a window inside WoW: three levels of Freedoom Phase 1, five skill levels, quick save and five save slots. |
| `04-sky-jewels.jpg` | Sky Jewels | RikyZ90's match-three puzzle. Four in a line sweeps a row; five, a T or an L bursts. |
| `05-sky-jewels-glade.jpg` | Sixty levels, six zones | From the Nightbloom Glade to the Astral Sanctum. Your level is saved per character. |
| `06-tetris.jpg` | Tetris | beemerwt's falling blocks with Hold and a ghost piece. Plays with the keyboard or a gamepad, and your run waits for you on any character. |

## After the project goes live

- Put the project's address into this repository's README, where it says "search for Polestar Arcade" under Install.
- Tell Polestar's maintainers the slug, so Polestar's own CurseForge page and its in-game "get Polestar Arcade on CurseForge" line can name it.

## Redrawing the art

The game renders in `shots/` come from Polestar's Feature Studio (`node tools/polestar.js studio` in Polestar's repository): the flight card is `flight-arcade/forever-1.0-ask`, and the three game windows are recorded the same way, each window opened and played a few moves. To redraw the avatar, the banner and the gallery after changing `brand.js` or a shot, run this from a Polestar checkout (this repository is its `addon/Polestar_Arcade` submodule):

```sh
node addon/Polestar_Arcade/curseforge/brand.js
```

It needs `rsvg-convert` (librsvg) and `magick` (ImageMagick). The description's pictures in `media/` are the shots made smaller with `magick`: the flight card 640 wide, Freedoom Arcade 836, Sky Jewels 600, Tetris 460.
