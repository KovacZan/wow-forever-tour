// Asks the planner of the website for tours with all kinds of settings. tests/planner.lua compares them with the addon.
//
//   node tools/build-golden.ts ../wow-forever-tour-website [how many] [seed]
import { writeFileSync } from 'node:fs';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';
import { lua } from './lua.ts';

const here = dirname(fileURLToPath(import.meta.url));
const site = resolve(process.argv[2] ?? join(here, '../../wow-forever-tour-website'));
const many = Number(process.argv[3] ?? 160);
const load = (file: string) => import(pathToFileURL(join(site, file)).href);
const { DATA } = await load('src/lib/data.ts');
const { plan, curves, CLASS_IDS } = await load('src/lib/planner/index.ts');
const { roles } = await load('src/lib/planner/jobs.ts');

// Small seeded generator, so that the same command writes the same file.
let s = Number(process.argv[4] ?? 20261226) >>> 0;
const r = () => (s = (s * 1664525 + 1013904223) >>> 0) / 4294967296;
const pick = <T>(a: T[]): T => a[Math.floor(r() * a.length)];
const some = (chance: number) => r() < chance;

const KEYS = ['skeleton', 'shadowforge', 'seal', 'city', 'crescent', 'dawn', 'blood', 'egg'];
const wings = DATA.wings as any[];
const inns = (f: string) => Object.entries(DATA.travel.hubs).filter(([, h]: any) => h.inn && (h.f === f || h.f === 'B')).map(([id]) => id);
const towns = (f: string) => Object.entries(DATA.travel.hubs).filter(([, h]: any) => h.f === f || h.f === 'B').map(([id]) => id);

function setup(i: number): any {
  const faction = i % 2 ? 'A' : 'H';
  const goal = (['all', 'gold', 'reals'] as const)[i % 3];
  if (i < 6) return { faction, goal };
  const cfg: any = {
    faction, goal,
    group: Array.from({ length: 5 }, () => ({ cls: pick(CLASS_IDS), mount: some(0.25) ? 60 : 100 })),
    hours: 1 + Math.floor(r() * 25) / 2,
    pace: pick([1, 0.8, 0.65]),
  };
  if (some(0.25)) cfg.keys = Object.fromEntries(KEYS.filter(() => some(0.35)).map((k) => [k, false]));
  if (some(0.25)) cfg.off = Object.fromEntries(wings.filter(() => some(0.3)).map((w) => [w.id, true]));
  if (some(0.25)) cfg.no = Object.fromEntries(wings.flatMap((w) => w.steps.filter((q: any) => q.group && some(0.15)).map((q: any) => [`${w.id}:${q.group}`, true])));
  if (some(0.25)) cfg.done = Object.fromEntries(wings.flatMap((w) => w.steps.filter(() => some(0.2)).map((q: any) => [`${w.id}:${q.i}`, true])));
  if (some(0.2)) cfg.start = pick(['door', ...towns(faction), ...wings.map((w) => `@${w.id}`)]);
  if (some(0.2)) cfg.bind = pick(inns(faction));
  if (some(0.15)) cfg.leaveTrick = true;
  if (some(0.15)) cfg.breather = pick([0, 5, 10]);
  if (some(0.15)) cfg.regroup = pick([0, 20]);
  if (some(0.15)) cfg.mine = { [pick(wings).id]: 30 + Math.floor(r() * 60) };
  if (some(0.15)) cfg.market = { [pick(['orb', 'living', 'mana', 'rune', 'oven'])]: Math.round(r() * 1000) / 100 };
  if (some(0.15)) cfg.realGold = Math.round(r() * 500) / 100;
  if (some(0.15)) cfg.weekly = pick(['curios', 'legal', 'plague', 'titan']);
  if (some(0.1)) cfg.seven = true;
  return cfg;
}

const near = (x: number) => Math.round(x * 1000) / 1000;
const cases = Array.from({ length: many }, (_, i) => {
  const cfg = setup(i);
  const p = plan(cfg, DATA);
  return {
    cfg,
    want: {
      reals: p.reals, extra: p.stops.reduce((n: number, q: any) => n + q.stop.extra, 0), gold: near(p.gold), sec: near(p.sec), value: near(p.value), travel: near(p.travel), bind: p.bind, start: p.start ?? undefined, empty: p.empty,
      stops: p.stops.map((q: any) => q.stop.parts.map((x: any) => `${x.run.id}${x.run.v + 1}`).join('+')),
      left: p.left, skipped: Object.keys(p.skipped).sort(),
    },
  };
});
// What each class brings, for a few groups.
const GROUPS = ['warrior priest shaman mage warlock', 'warrior priest shaman hunter paladin', 'druid druid hunter rogue rogue', 'warrior priest shaman mage rogue', 'rogue warlock warlock priest druid'];
const teams = GROUPS.map((group, i) => {
  const cfg = {
    faction: i % 2 ? 'A' : 'H', goal: i < 4 ? 'all' : 'reals', hours: 6,
    group: group.split(' ').map((cls, k) => ({ cls, mount: (i + k) % 4 ? 100 : 60 })),
    ...(i % 2 ? { keys: { skeleton: false, crescent: false, city: false } } : {}),
  };
  const r = roles(plan(cfg, DATA));
  // A tour that can't be done at all without a class takes forever.
  const sec = (x: number) => (Number.isFinite(x) ? near(x) : -1);
  return { cfg, worth: r.values.map((v: any) => ({ sec: sec(v.sec), lost: v.lost })), swaps: r.swaps.map((v: any) => ({ i: v.i + 1, cls: v.cls, sec: near(v.sec) })) };
});
const c = curves({}, DATA);
const body = [
  `golden.cases = ${lua(cases)}`,
  `golden.curves = ${lua({ gold: c.gold.map((q: any) => [q.h, near(q.v)]).flat(), reals: c.reals.map((q: any) => [q.h, near(q.v)]).flat() })}`,
  `golden.teams = ${lua(teams)}`,
].join('\n\n');
writeFileSync(join(here, '../tests/golden.lua'), `-- What the planner of the website says. Made by tools/build-golden.ts.\nlocal golden = {}\n\n${body}\n\nreturn golden\n`);
console.log(`${cases.length} tours`);
