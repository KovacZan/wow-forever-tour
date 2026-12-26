# WoW Forever Tour, the addon

[wowforevertour.com](https://wowforevertour.com) inside the game. It plans a day of level 60 dungeons for Tarnished Undermine Reals: the fastest order, the travel between the dungeons and the route inside each one. The windows are made from Blizzard's own frames, fonts and pictures.

For World of Warcraft Forever, interface 16001. English only.

| Part | What it does |
| --- | --- |
| Tour | Your five classes, goal, time limit, speed and start. Shows the order with clock times, every travel step and the world map. |
| Dungeons | Boss order with a map for all twelve dungeons, what to skip, keys and notes. |
| Reals | Reals you hold and looted today, which bosses pay, and what Pix Xizzix sells. |
| Gold | Gold per hour, what a Real is worth, your own auction prices and clear times. |
| Options | Towns, hearthstone, breaks, dungeons to leave out, keys you have. |
| Tracker | A small list like the one for quests: the way to the next stop, and the bosses once you are inside. |
| Minimap | A button on its border with the icon of the website. Click to open the window, right click for the options, drag to move it. It can be switched off in the options. |

A boss is ticked off by himself as soon as his Real is in your purse. Bosses without a Real are ticked off when they die, and so is everybody while your purse is full. The daily reset clears the ticks. When the party is full, the tour is planned for its classes.

## Install

1. Run `tools/pack.sh`, or take a zip that somebody made with it.
2. Unpack it into `World of Warcraft\_forever_\Interface\AddOns\`. The folder there must be called `WoWForeverTour`.
3. Start the game again if it was running.

## Use

| Command | What it does |
| --- | --- |
| `/wft` | Opens or closes the window. The button and the addon list at the minimap and a key of your choice do the same. |
| `/wft share` | Sends the tour to your group |
| `/wft way` | Sets a waypoint to the next dungeon, with TomTom if you have it |
| `/wft here` | Plans the rest of the day from where you are |
| `/wft track` | Turns the tracker on or off |

Click one of your five to change the class or the mount. A right click on a dungeon offers a waypoint, ticks off all of its bosses or leaves it out of the tour.

## Files

| Folder | What is in it |
| --- | --- |
| `WoWForeverTour/Data` | Dungeons, routes, travel, prices and maps. Written by the tools, so don't edit them by hand. |
| `WoWForeverTour/Media` | Floor plans and the few pictures the game doesn't have |
| `WoWForeverTour/Planner` | The planner of the website in Lua. It knows nothing about the game or the windows. |
| `WoWForeverTour/Core` | Settings, group, kills, sharing and waypoints |
| `WoWForeverTour/UI` | The window with its five tabs, the tracker, the button at the minimap and the settings page |
| `tools` | Turns the data of the website into the files above |
| `tests` | See below |

## When the website changes

The website is the only place where the data is edited. With [wow-forever-tour-website](https://github.com/KovacZan/wow-forever-tour-website) next to this folder, after an `npm install` in it, and Node 22.18 or newer:

```sh
node tools/build-maps.ts     # floor plans, only if they changed
node tools/build-art.ts      # small pictures, only if they changed
node tools/build-data.ts     # everything else
node tools/build-golden.ts   # what the planner of the website says, for the tests, about a minute
tests/run.sh
```

- Creature and encounter ids are in `tools/bosses.ts`. A new boss needs one there, or nothing ticks it off.
- If the planner of the website changes, change `WoWForeverTour/Planner` in the same way until the tests agree.
- Raise the version in `WoWForeverTour/WoWForeverTour.toc`, and the interface number when the game has a new one (`/dump (select(4, GetBuildInfo()))`).

## Tests

`tests/run.sh` compares the planner with the website on 160 tours. It needs Lua 5.1.

With two public repositories about the game it also opens the addon in a stand-in for the client: every tab, button, menu and tooltip for both sides, kills, groups, the daily reset, broken settings, small screens and random clicks. The stand-in runs Blizzard's own interface files, so the windows get their real sizes. The commands are at the top of `tests/run.sh`.

It can't tell what only the game knows, such as the way a picture looks on your screen or a change in the next patch. So have a look in the game before you publish a version.

## Credits

- Flight times: [InFlight](https://github.com/LudiusMaximus/InFlight), MIT.
- Mob positions, walking paths and drop rates: worked out from [cmangos classic-db](https://github.com/cmangos/classic-db), GPL-3.0.
- Icon: Crossed axes by Lorc from [game-icons.net](https://game-icons.net), [CC BY 3.0](https://creativecommons.org/licenses/by/3.0/), in the colors of the website.
- Creature and encounter ids: checked with [AllTheThings](https://github.com/ATTWoWAddon/AllTheThings), MIT, and [Deadly Boss Mods](https://github.com/DeadlyBossMods/DBM-Dungeons).

The credits for the players are in `WoWForeverTour/Credits.txt`, with the license of InFlight. It has to stay in the zip.

A fan project. Not affiliated with Blizzard Entertainment.
