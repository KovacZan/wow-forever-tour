![WoW Forever Tour: all twelve level 60 dungeons in one day, planned inside the game](.github/banner.jpg)

# WoW Forever Tour, the addon

[wowforevertour.com](https://wowforevertour.com) inside the game. It plans a day of level 60 dungeons for Tarnished Undermine Reals: the fastest order, the travel between the dungeons and the route inside each one. The windows are made from Blizzard's own frames, fonts and pictures.

For World of Warcraft Forever, interface 16001. English only.

| Part | What it does |
| --- | --- |
| Tour | Your five classes, goal, time limit, speed and start. Shows the order with clock times, every travel step and the world map. |
| Dungeons | Boss order with a map for all twelve dungeons, what to skip, keys and notes. |
| Reals | Reals you hold and looted today, which bosses pay, and what Pix Xizzix sells. |
| Gold | Gold per hour, what a Real is worth, auction prices and clear times. The prices come from [Auctionator](https://www.curseforge.com/wow/addons/auctionator) if you have it, and you can type your own. |
| Options | Towns, hearthstone, breaks, dungeons to leave out, keys you have. |
| Tracker | A small list like the one for quests: the way to the next stop, and the bosses once you are inside. |
| Minimap | A button on its border with the icon of the website. Click to open the window, right click for the options, drag to move it. It can be switched off in the options. |

A boss is ticked off by himself as soon as his Real is in your purse. Bosses without a Real are ticked off when they die, and so is everybody while your purse is full. The daily reset clears the ticks. When the party is full, the tour is planned for its classes.

## Install

1. Download this repository with **Code**, **Download ZIP**, and unpack it.
2. Copy the folder `WoWForeverTour` from it into `World of Warcraft\_forever_\Interface\AddOns\`.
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

## Credits

- Flight times: [InFlight](https://github.com/LudiusMaximus/InFlight), MIT.
- Mob positions, walking paths and drop rates: worked out from [cmangos classic-db](https://github.com/cmangos/classic-db), GPL-3.0.
- Icon: Crossed axes by Lorc from [game-icons.net](https://game-icons.net), [CC BY 3.0](https://creativecommons.org/licenses/by/3.0/), in the colors of the website.
- Creature and encounter ids: checked with [AllTheThings](https://github.com/ATTWoWAddon/AllTheThings), MIT, and [Deadly Boss Mods](https://github.com/DeadlyBossMods/DBM-Dungeons).

The credits for the players are in `WoWForeverTour/Credits.txt`, with the license of InFlight.

## License

The addon is under the [MIT License](LICENSE). What others made is not part of that and keeps its own license: everything under [Credits](#credits), such as the icon (CC BY 3.0) and the data worked out from cmangos classic-db (GPL-3.0). Names and pictures from the game belong to Blizzard Entertainment.

A fan project. Not affiliated with Blizzard Entertainment.

To work on the addon, see [DEVELOPMENT.md](DEVELOPMENT.md).
