# Thick as Thieves

A rogue's toolkit for **World of Warcraft: Forever** (Interface 16001).

Thick as Thieves is a suite: a small core plus modules you can switch on or off
individually in the game's AddOns list.

| Folder | What it is |
|---|---|
| `ThickAsThieves` | The core: one stats window, one settings page, one minimap button, and the shared look |
| `ThickAsThieves_BRDBuddy` | BRD Buddy: pickpocket marks, gold per hour banner, Blackrock Depths coffer and run stats |
| `ThickAsThieves_Poisons` | Apply, refresh and craft poisons from one action bar macro |
| `ThickAsThieves_Consumables` | Reminders for poisons, weapon enhancements (stones and oils) and food |
| `ThickAsThieves_Lockpicking` | Right-click a locked box, or hover it and press your key, to pick the lock |
| `ThickAsThieves_Combat` | Colors the game's own energy bar (Personal Resource Display) to show when Shank is ready to press and when to spend before you waste energy, with the word on the bar, and adds buff and proc icons beside the game's Cooldown Manager for what it doesn't track (Crusader, trinkets, your own) |

## Install

**WowUp (recommended):** *Get Addons → Install from URL* and paste
`https://github.com/BenjaminSlate-cloud/Thick-as-Thieves`.

**Manual:** download `ThickAsThieves-vX.Y-forever.zip` from the latest release and copy
every folder inside it into:

```
World of Warcraft/_forever_/Interface/AddOns/
```

## Combat module in combat

WoW Forever hides buff and debuff details from addons during combat. The Combat module
never reads them in a fight: it gives the game's own aura containers the spell IDs to
watch, and the game draws the icons and times beside its Cooldown Manager. Out of combat
it learns spell IDs by name, so an icon that never shows starts working once that buff has
been up out of combat once. The energy bar's color comes from a color curve the game
evaluates, so it changes in combat too. The word on the bar (Shank, Spend) works the
same way: each word has its own curve that makes it visible only in its own energy range.
Smart colors are a Shank indicator: Shank (green) when Shank is ready and pressing it won't
overcap you, Spend (orange) when you're about to waste energy at the cap, and the game's own
yellow (Build) otherwise. Adrenaline Rush doubles the regen it plans with and Eureka! lowers
costs while they're up, and with Boot Knife the Shank color waits for 3 combo points or fewer
(when the game shows them), following the Rogue Handbook's (wowrogue.gg) WoWSims-based rotations.

## Look

Windows are journals: a dark leather cover with a stitched spine down the left, rounded
right corners, the game's gold title and close button, and bookmark ribbons sticking out of
the right edge for tabs. The page is set into the cover, near-black. Each window is as tall as
its tallest tab needs, so there's no empty space at the bottom, and every tab shares that height. Inside, it's an old notebook: a warm dark page with faint ruled lines; each section on a
warm panel with a bronze edge and its label underlined in gold. Text is the game's own Friz
Quadrata in warm off-white; checkboxes are bronze squares with a gold tick; buttons are dark
leather with a bronze edge, and one gold primary button; icons have the Cooldown Manager's
rounded frame. Popups are the game's dark dialogs.

The BRD Buddy banner matches: a warm dark panel with a bronze edge and a short gold line,
parchment labels and warm white values in Friz Quadrata, and small leather buttons.

## Using it

- **Minimap button:** click to open the stats window, right-click to show or hide the BRD Buddy banner (or open settings when BRD Buddy is off), drag to move. The gear in the window opens settings.
  The suite also appears in the game's AddOns button next to the minimap.
- **Stats window** (`/tat`): a Status tab with your rogue at a glance (each weapon's poison
  and time left, food and stones, this session's gold, reagents and lockpicking, and quick
  buttons), then one or more tabs per module. Which modules are installed is listed on the
  Options page.
- **Settings:** the gear at the top right of the window, or *Options → AddOns → Thick as Thieves* (`/tat config`), with a page per module.

## BRD Buddy module

- **Banner:** Raw, Sellables and Total on top; Current Instance, Time and GPH below, in
  aligned columns with gold and silver coin icons. Start/Pause and Reset buttons. Click it
  to open BRD Buddy, drag to move, hover for a full breakdown. Drag its bottom-right corner
  to resize it (double-click the corner to reset). A short "+gold" rises above the Total as
  you earn.
- **Sellables:** each looted item counts at whichever pays more: its AH price after the 5%
  cut (Auctionator or TSM) or its vendor price.
- **Pickpocket marks:** a small gold-rimmed mark above mobs you've pickpocketed, its gold face sweeping round as the 8 minutes until their pockets refill run out. Marks
  stay with the mob when it leaves the screen, in dungeons too. Inside dungeons the game hides
  mob IDs from addons, so the game itself is asked to match each nameplate to the mobs you've
  picked.
- **BRD Buddy tab** in the main window (`/tat buddy`, or click the banner): everything on one
  page that scrolls: this session, the current run, **coffer** averages and break-even key
  prices (Relic and Dark Coffer), **BRD runs** (averages per run, best and recent runs) and
  **lifetime** Blackrock Depths totals. Scroll with the mouse wheel or the slim bar on the right.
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

- **Poisons** and **weapon enhancements** (a sharpening stone, weightstone or oil; a weapon
  holds one at a time): choose the main hand, off hand or both, and how many minutes before it
  runs out to warn you.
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
| `/tat buddy` | Open or close the BRD Buddy tab |
| `/tat coffer`, `/tat runs`, `/tat lifetime` | Open BRD Buddy scrolled to that part |
| `/tat coffer report` | Print coffer stats to chat |
| `/tat scan` | Search the AH for coffer item prices (AH must be open), same as the **Scan Coffer Prices** button under the AH window |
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
