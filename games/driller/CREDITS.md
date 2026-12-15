# Deep Driller

A digging game for Polestar Arcade by hologramm0220, written with the help of an AI model (Claude Opus 5.5) in December 2026.
An original game in the digging genre: its own name, world, ores, story and look, all drawn with plain coloured
textures and Polestar's widgets and theme. It ships no media files.

GPL-3.0-only, as Polestar: see LICENSE-GPL-3.0.txt.

- `DrillerEngine.lua`: the rules, with no frames: the world, the driller's physics, the station's shop and the saved
  run (`Polestar_DrillerDB`, for the whole account).
- `Driller.lua`: the window, its keys and the station; registers with `Polestar.Arcade` as `driller`.

Open it with `/polestar drill`, from the flight card, or from the guide window's menu once it is the game picked under
Integrations > Flight arcade. Its texts are translated with Polestar's (`Polestar_<locale>/Interface.lua`).
