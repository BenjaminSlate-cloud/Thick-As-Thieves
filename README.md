# Thick as Thieves

A rogue's toolkit for **World of Warcraft: Forever** (Interface 16001).

Thick as Thieves is a suite: a small core plus modules you can switch on or off
individually in the game's AddOns list.

| Folder | What it is |
|---|---|
| `ThickAsThieves` | The core: one stats window, one settings page, one minimap button, and the shared look |
| `ThickAsThieves_BRDBuddy` | BRD Buddy: pickpocket marks, gold per hour banner, Blackrock Depths coffer and run stats |
| `ThickAsThieves_Poisons` | Apply, refresh and craft poisons from one action bar macro |
| `ThickAsThieves_Consumables` | Reminders for poisons, sharpening stones and weightstones, weapon oils and food |
| `ThickAsThieves_Lockpicking` | Right-click a locked box, or hover it and press your key, to pick the lock |

## Install

**WowUp (recommended):** *Get Addons → Install from URL* and paste
`https://github.com/BenjaminSlate-cloud/Thick-as-Thieves`.

**Manual:** download `ThickAsThieves-vX.Y-forever.zip` from the latest release and copy
every folder inside it into:

```
World of Warcraft/_forever_/Interface/AddOns/
```

## Look

The suite draws its own frames ("Shadow and steel"): near-black windows with thin steel
edges, a cut top-right corner and a rogue-yellow blade along the top; tabs along the top,
outline buttons and square checkboxes. Text is set in Fira Sans, bundled in
`ThickAsThieves/Fonts` under the SIL Open Font License (`FiraSans-OFL.txt`).

## Using it

- **Minimap button:** click to open the stats window, right-click for settings, drag to move.
  The suite also appears in the game's AddOns button next to the minimap.
- **Stats window** (`/tat`): an Overview tab showing which modules are installed, then one or
  more tabs per module.
- **Settings:** the gear at the top right of the window, or *Options → AddOns → Thick as Thieves* (`/tat config`), with a page per module.

## BRD Buddy module

- **Banner:** Raw, Sellables and Total on top; Current Instance, Time and GPH below, in
  aligned columns with gold and silver coin icons. Start/Pause and Reset buttons. Click it
  to open BRD Buddy, drag to move, hover for a full breakdown. Drag its bottom-right corner
  to resize it (double-click the corner to reset). A short "+gold" rises above the Total as
  you earn.
- **Sellables:** each looted item counts at whichever pays more: its AH price after the 5%
  cut (Auctionator or TSM) or its vendor price.
- **Pickpocket marks:** a gold circle above mobs you've pickpocketed in the last 8 minutes.
- **BRD Buddy tab** in the main window: this session, the current run, break-even key
  prices and your lifetime total at a glance, with an **Open BRD Buddy** button.
- **BRD Buddy window** (`/tat buddy`, or click the banner): **Coffers** (Relic and Dark Coffer
  averages and break-even key price), **BRD Runs** (averages per run, best and recent runs)
  and **Lifetime** (lifetime Blackrock Depths totals), with a button back to the main window.
- **Coming from Pickpocket Tracker?** Your coffer stats, runs and lifetime totals are
  imported automatically the first time you log in with both installed, and the old
  addon is turned off. `/brdb` is a shortcut for the module's commands (`/brdb hide`, `/brdb show`,
  `/brdb start`…), and the old `/ppt` still works too.

## Poisons module

- **One action bar macro** (`PoisonMgr`): each press puts the next poison on the weapon that
  needs it, or refreshes the one with the least time left. With none in your bags, a press
  opens Poisons and the next press crafts one.
- **Poisons tab:** each weapon's poison, time left and bag count, a Change button, what the
  next press will do, and **Get Action Bar Macro**.
- **Reagent restock:** at a poison or reagent vendor, a **Buy reagents** button appears
  beside the vendor window (hover it to see what it will buy and the cost). Clicking it tops
  up Flash Powder (Vanish) and Blinding Powder (Blind) to the amounts you set, and buys the reagents to
  craft each weapon's poison up to a full stack (or the amount you set). Recipes are read
  from your Poisons window, so open it once; until then Classic recipes are used. Settings
  are on the Poisons tab, and `/tat restock` turns it all on or off. Characters with the
  **Reagent Economy** legacy talent skip restocking.
- **Minimap tooltip:** your weapons' poison status at a glance.
- **Coming from Poison Manager?** Your poison choices are imported the first time you log
  in with both installed, the old addon is turned off, and your existing `PoisonMgr` macro
  keeps working. `/poison` still works as a shortcut for the module's commands.

## Consumables module

Reminds you, out of combat, when something you use is missing or about to run out. Each kind
has its own settings on the **Consumables** tab of the stats window (`/tat consumables`):

- **Poisons**, **sharpening stones and weightstones**, and **weapon oils:** choose the main
  hand, off hand or both, and how many minutes before it runs out to warn you.
- **Food:** remind you when you don't have the Well Fed buff, or it's running out.

Reminders show in a small panel, one line per consumable, such as "Poison   MH missing · OH 4 min"
(click it to open the tab, drag to move, drag its corner to resize), only in dungeons and raids unless you turn that off. `/tat consumables check`
lists them in chat.

## Lockpicking module

Hover a locked box in your bags, or in the trade window's "Will not be traded" slot, and
right-click to cast Pick Lock on it, or press your pick lock key. Left-click and dragging
work as normal. Rogues only, out of combat (the game doesn't allow it in combat).

Set the key on the **Lockpicking** tab of the stats window: click the key button, then press
a key (Shift, Ctrl and Alt combinations work; right-click the button to clear it). The key
only picks locks while you're hovering a locked box; the rest of the time it does what it
normally does. Right-click picking can be turned off there too, or under
*Options → AddOns → Thick as Thieves → Lockpicking*.

## Commands

`/tat` and `/thieves` both work. Type `/tat help` in game for the full list, including
each module's commands.

| Command | What it does |
|---|---|
| `/tat` | Open or close the stats window |
| `/tat config` | Open Options > AddOns > Thick as Thieves |
| `/tat help` | Show all commands |
| `/tat debug` | Turn debug messages on or off |
| **BRD Buddy** | |
| `/tat start`, `/tat pause` | Start or pause tracking |
| `/tat gold` | Reset the banner (runs and lifetime totals are kept) |
| `/tat show`, `/tat hide` | Show or hide the banner |
| `/tat buddy` | Open or close the BRD Buddy window |
| `/tat coffer`, `/tat runs`, `/tat lifetime` | Open BRD Buddy on that tab |
| `/tat coffer report` | Print coffer stats to chat |
| `/tat scan` | Search the AH for coffer item prices (AH must be open) |
| `/tat runs new` | Save the current run and start a new one |
| `/tat runs gap <minutes>` | Minutes away before a new run starts automatically (default 30) |
| `/tat runs ask <minutes>` | Minutes without a new BRD run before entering BRD asks (default 25) |
| `/tat marks` | Clear pickpocket marks |
| `/tat reset` | Clear pickpocket marks and reset the banner |
| `/tat coffer reset` | Clear coffer stats |
| `/tat coffer merge` | Move unidentified containers into Relic Coffer stats |
| `/tat runs reset` | Clear run history and restart the current run |
| `/tat lifetime reset` | Clear lifetime totals |
| **Poisons** | |
| `/tat poisons` | Open the stats window on the Poisons tab |
| `/tat mh <poison>`, `/tat oh <poison>` | Choose a weapon's poison, e.g. `/tat mh instant 5`, `/tat oh deadly 4`, or `none` |
| `/tat status` | Show each weapon's poison, time left and bag count |
| `/tat macro` | Put the PoisonMgr macro on your cursor |
| `/tat restock` | Turn reagent restocking at vendors on or off (Vanish, Blind and poisons) |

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
