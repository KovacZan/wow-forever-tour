# Development

How the addon is built, updated and tested. What it does and how to install it is in the [README](README.md).

## Files

| Folder | What is in it |
| --- | --- |
| `WoWForeverTour/Data` | Dungeons, routes, travel, prices and maps. Written by the tools, so don't edit them by hand. |
| `WoWForeverTour/Media` | Floor plans and the few pictures the game doesn't have |
| `WoWForeverTour/Planner` | The planner of the website in Lua. It knows nothing about the game or the windows. |
| `WoWForeverTour/Core` | Settings, group, kills, sharing and waypoints |
| `WoWForeverTour/UI` | The window with its five tabs, the tracker, the button at the minimap and the settings page |
| `tools` | Turns the data of the website into the files above |
| `tests` | See [Tests](#tests) |

## When the website changes

The website is the only place where the data is edited. With [wow-forever-tour-website](https://github.com/KovacZan/wow-forever-tour-website) next to this folder, after an `npm install` in it, and Node 22.18 or newer:

```sh
node tools/build-maps.ts     # floor plans, only if they changed
node tools/build-art.ts      # small pictures, only if they changed
node tools/build-banner.ts   # the banner of the README, only if the gates or the fonts changed
node tools/build-data.ts     # everything else
node tools/build-golden.ts   # what the planner of the website says, for the tests, about a minute
tests/run.sh
```

- Creature and encounter ids are in `tools/bosses.ts`. A new boss needs one there, or nothing ticks it off.
- Item ids of what drops sell for are in `tools/items.ts`. A new good needs one there.
- If the planner of the website changes, change `WoWForeverTour/Planner` in the same way until the tests agree.
- Raise the version in `WoWForeverTour/WoWForeverTour.toc`, and the interface number when the game has a new one (`/dump (select(4, GetBuildInfo()))`).

## Tests

`tests/run.sh` compares the planner with the website on 160 tours. It needs Lua 5.1.

With two public repositories about the game it also opens the addon in a stand-in for the client: every tab, button, menu and tooltip for both sides, kills, groups, the daily reset, broken settings, small screens and random clicks. The stand-in runs Blizzard's own interface files, so the windows get their real sizes. The commands are at the top of `tests/run.sh`.

It can't tell what only the game knows, such as the way a picture looks on your screen or a change in the next patch. So have a look in the game before you publish a version.

## Pack a zip

`tools/pack.sh` packs the addon as it is in the last commit into `dist/WoWForeverTour-<version>.zip`. Unpacked into `World of Warcraft\_forever_\Interface\AddOns\`, it is ready to play. `WoWForeverTour/Credits.txt` has to stay in the zip.

## Builds

GitHub runs all tests on every push, to any branch. On `main`, if they pass, it also:

- packs the addon and keeps the zip on the page of the run in the [Actions tab](https://github.com/KovacZan/wow-forever-tour/actions), under Artifacts, with the version and the commit in its name.
- publishes the zip as a [release](https://github.com/KovacZan/wow-forever-tour/releases), if the version in `WoWForeverTour/WoWForeverTour.toc` has none yet. So raise the version to release.

The two repositories about the game are fixed to one commit each in `.github/workflows/build.yml`. After a game patch, put newer commits there.
