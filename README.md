# Thick as Thieves

A rogue's toolkit for **World of Warcraft: Forever** (Interface 16001).

Thick as Thieves is a suite: a small core plus modules you can switch on or off
individually in the game's AddOns list.

| Folder | What it is |
|---|---|
| `ThickAsThieves` | The core: one stats window, one settings page, one minimap button, and the shared look |
| `ThickAsThieves_Pickpocket` | Pickpocket marks, gold per hour, BRD coffer and run stats, right-click lockpicking *(coming next)* |
| `ThickAsThieves_Poisons` | Apply, refresh and craft poisons from one action bar macro *(coming after that)* |

## Install

**WowUp (recommended):** *Get Addons → Install from URL* and paste
`https://github.com/BenjaminSlate-cloud/Thick-as-Thieves`.

**Manual:** download `ThickAsThieves-vX.Y-forever.zip` from the latest release and copy
every folder inside it into:

```
World of Warcraft/_forever_/Interface/AddOns/
```

## Using it

- **Minimap button:** click to open the stats window, right-click for settings, drag to move.
  The suite also appears in the game's AddOns button next to the minimap.
- **Stats window** (`/tat`): an Overview tab showing which modules are installed, then one or
  more tabs per module.
- **Settings:** *Options → AddOns → Thick as Thieves* (`/tat config`), with a page per module.

## Commands

`/tat` and `/thieves` both work. Type `/tat help` in game for the full list, including
each module's commands.

| Command | What it does |
|---|---|
| `/tat` | Open or close the stats window |
| `/tat config` | Open Options > AddOns > Thick as Thieves |
| `/tat help` | Show all commands |
| `/tat debug` | Turn debug messages on or off |

## For module authors

Modules are separate addons that list `## Dependencies: ThickAsThieves` and call
`ThickAsThieves.RegisterModule(key, definition)` to add window tabs, settings,
commands and minimap tooltip lines. Shared helpers live on the `ThickAsThieves`
table: money with coin icons, versioned saved data, and UI building blocks.

## Releases

Releases are built by `.github/workflows/release.yml` whenever the `## Version:` line in
`ThickAsThieves/ThickAsThieves.toc` changes. Every push is first checked with
[luacheck](https://github.com/lunarmodules/luacheck) (settings in `.luacheckrc`); test
builds (versions containing `-test`) are never released.
