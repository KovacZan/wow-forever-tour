// Turns the data of wowforevertour.com into Lua files for the addon.
//
//   node tools/build-data.ts ../wow-forever-tour-website
//
// The website is the only place where the data is edited by hand. Boss ids live here, in tools/bosses.ts:
// the website has no use for them.
import { readFileSync, writeFileSync } from 'node:fs';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';
import { BOSSES, INSTANCES, UI_MAPS } from './bosses.ts';
import { ITEMS } from './items.ts';
import { lua, plain } from './lua.ts';

const here = dirname(fileURLToPath(import.meta.url));
const site = resolve(process.argv[2] ?? join(here, '../../wow-forever-tour-website'));
const out = join(here, '../WoWForeverTour/Data');
const load = (file: string) => import(pathToFileURL(join(site, file)).href);
const json = (file: string) => JSON.parse(readFileSync(join(site, file), 'utf8'));

const { DATA } = await load('src/lib/data.ts');
const { GOODS, AFTER_CUT } = await load('src/data/market.ts');
const { SHOP, PRICES } = await load('src/data/shop.ts');
const { CHECKED } = await load('src/data/checked.ts');
const { FLIGHTS } = await load('src/data/travel.ts');
const { WEEKLY } = await load('src/lib/planner/config.ts');

const written: string[] = [];
function write(name: string, what: string, body: string): void {
  const text = `-- ${what}\n-- Made by tools/build-data.ts from the data of wowforevertour.com. Edit it there, not here.\nlocal _, ns = ...\n\n${body}\n`;
  writeFileSync(join(out, name), text);
  written.push(`${name} ${(text.length / 1024).toFixed(0)} KB`);
}
const round = (x: number, by = 10) => Math.round(x * by) / by;

// ------------------------------------------------------------------ dungeons

const wings = DATA.wings.map((w: any) => {
  const map = UI_MAPS[w.way[0]];
  if (!map) throw new Error(`No map id for ${w.way[0]}`);
  const steps = w.steps.map((s: any) => {
    const id = BOSSES[w.id][s.i];
    if (!id) throw new Error(`No boss ids for ${w.id}: ${s.i}`);
    return { ...s, ...id };
  });
  for (const i of Object.keys(BOSSES[w.id])) if (!w.steps.some((s: any) => s.i === i)) throw new Error(`${w.id}: ${i} is not on the website`);
  return { ...w, way: { map, x: w.way[1], y: w.way[2] }, instance: INSTANCES[w.id], steps };
});
const places = Object.entries(DATA.places).map(([id, p]: any) => ({ id, ...p }));
write('Dungeons.lua', 'The twelve dungeons: bosses, tips, keys and quests.', [
  `ns.Data = { checked = ${lua(CHECKED)} }`,
  `ns.Data.wings = ${lua(wings)}`,
  `-- Wings at the same place, in the order you run them.\nns.Data.places = ${lua(places)}`,
].join('\n\n'));

// ------------------------------------------------------------------ routes and travel

/** Goods as a flat list, { "orb", 1.2, "rune", 0.6 }, so that sums always come out the same. */
const goods = (x: Record<string, number> | undefined) => (x ? Object.entries(x).flat() : undefined);
const routes = Object.fromEntries(DATA.wings.map((w: any) => {
  const r = DATA.routes[w.id];
  return [w.id, {
    sketch: r.sketch,
    legs: r.legs.map((l: any) => ({ s: l.s, m: l.m, g: l.g, y: l.y, x: goods(l.x) })),
    // Lua counts from one.
    variants: r.variants.map((v: any) => ({ d: v.d, l: v.l.map((i: number) => i + 1), m: v.m, x: v.x })),
  }];
}));
write('Routes.lua', 'Every route through every dungeon: minutes, gold and yards for each leg.\n-- legs: s = step, m = minutes, g = gold each, y = yards, x = goods for the auction house (whole group).\n-- variants: d = what is left out, l = legs, m = minutes, x = seconds back to the door.', `ns.Data.routes = ${lua(routes)}`);

const T = DATA.travel;
const order = (o: object) => Object.keys(o);
const travel = {
  hubs: T.hubs, hubOrder: order(T.hubs), doors: T.doors, doorOrder: order(T.doors),
  roads: T.roads, links: T.links.map(({ n, ...l }: any) => l), wings: T.wings, switches: T.switches, cast: T.cast,
  speed: { fast: T.speed[100], slow: T.speed[60] },
};
const flights = (side: string) => Object.entries(DATA.flights[side]).map(([a, to]: any) => ({ a, to: Object.entries(to).flat() }));
write('Travel.lua', 'Towns, doors, roads, boats and flight times.\n-- Flight times were recorded by InFlight, see Licenses/InFlight.txt.\n-- hubs: c = 0 Eastern Kingdoms, 1 Kalimdor, x/y = world position, inn = seconds to the innkeeper, port = seconds from the portal.', [
  `ns.Data.travel = ${lua(travel)}`,
  `ns.Data.flights = {\n  H = ${lua(flights('H'), 1)},\n  A = ${lua(flights('A'), 1)},\n}`,
  `-- Direct flights, for drawing the tour on the map.\nns.Data.direct = ${lua(FLIGHTS)}`,
].join('\n\n'));

// ------------------------------------------------------------------ gold

const goodsList = Object.entries(GOODS as Record<string, object>).map(([id, g]) => {
  if (!ITEMS[id]) throw new Error(`No item id for ${id}`);
  return { id, item: ITEMS[id], ...g };
});
const list = (o: Record<string, object>) => Object.entries(o).map(([id, v]) => ({ id, ...v }));
write('Market.lua', 'What drops sell for, and what Reals buy.', [
  `-- Middle of eight auction houses on the day in ns.Data.checked, in gold. item is the item id, for Auctionator.\nns.Data.goods = ${lua(goodsList)}`,
  `ns.Data.afterCut = ${AFTER_CUT}`,
  `ns.Data.shop = ${lua(SHOP.map(({ note, ...s }: any) => ({ ...s, note: note || undefined })))}`,
  `ns.Data.prices = ${lua(PRICES)}`,
  `ns.Data.weekly = ${lua(list(WEEKLY))}`,
].join('\n\n'));

// ------------------------------------------------------------------ maps

/** Points as x, y pairs. The height only matters on the website. */
const flat = (a: number[]) => Array.from({ length: a.length / 3 }, (_, i) => [round(a[i * 3]), round(a[i * 3 + 1])]).flat();
const { frames } = JSON.parse(readFileSync(join(here, 'maps.json'), 'utf8'));
const maps = Object.fromEntries(DATA.wings.map((w: any) => {
  const m = json(`src/data/maps/${w.id}.json`);
  const f = frames[w.id];
  if (!f) throw new Error(`${w.id}: run tools/build-maps.ts first`);
  const steps = new Set(w.steps.map((s: any) => s.i));
  return [w.id, {
    // The picture shows this square, in yards.
    x: f.x, y: f.y, size: f.size,
    sketch: m.sketch,
    start: [round(m.start[0]), round(m.start[1])],
    marks: Object.fromEntries(Object.entries(m.marks).filter(([k]) => steps.has(k)).map(([k, p]: any) => [k, [round(p[0]), round(p[1])]])),
    legs: m.legs.map(flat),
    places: m.places.map(([n, x, y]: any) => [n, round(x), round(y)]),
    skips: m.skips.map(([n, x, y]: any) => [n, round(x), round(y)]),
  }];
}));
write('Maps.lua', 'Walking paths on the dungeon maps, in yards. East is +x, south is +y.\n-- Worked out from mob positions in cmangos classic-db. The floor plans are pictures in Media/Maps.', `ns.Data.maps = ${lua(maps)}`);

console.log(written.join('\n'));
void plain;
