// Draws the floor plans of the dungeons as ink on nothing, for the parchment in the addon.
//
//   node tools/build-maps.ts ../wow-forever-tour-website
//
// Needs the website with its node_modules (for sharp). Writes WoWForeverTour/Media/Maps/*.tga and tools/maps.json,
// which tells build-data.ts what part of the dungeon each picture shows.
import { mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import { createRequire } from 'node:module';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';
import { tga } from './tga.ts';

const here = dirname(fileURLToPath(import.meta.url));
const site = resolve(process.argv[2] ?? join(here, '../../wow-forever-tour-website'));
const out = join(here, '../WoWForeverTour/Media/Maps');
const sharp = createRequire(join(site, 'package.json'))('sharp');
const { ring, soft, triples } = await import(pathToFileURL(join(site, 'src/lib/view/mapShapes.ts')).href);
const { WINGS } = await import(pathToFileURL(join(site, 'src/data/wings.ts')).href);

const INK = '#2b1608';
const PAD = 0.03;
mkdirSync(out, { recursive: true });

const pairs = (a: number[]) => Array.from({ length: a.length / 2 }, (_, i) => [a[i * 2], a[i * 2 + 1]]);
const frames: Record<string, { x: number; y: number; size: number }> = {};
for (const { id } of WINGS) {
  const m = JSON.parse(readFileSync(join(site, `src/data/maps/${id}.json`), 'utf8'));
  const pts: number[][] = [...m.floor.flatMap(pairs), ...m.legs.flatMap(triples), ...Object.values(m.marks), m.start, ...m.places.map((p: any) => [p[1], p[2]])];
  const [x0, x1] = [Math.min(...pts.map((p) => p[0])), Math.max(...pts.map((p) => p[0]))];
  const [y0, y1] = [Math.min(...pts.map((p) => p[1])), Math.max(...pts.map((p) => p[1]))];
  const size = Math.ceil(Math.max(x1 - x0, y1 - y0) * (1 + PAD * 2));
  const frame = { x: Math.round((x0 + x1 - size) / 2), y: Math.round((y0 + y1 - size) / 2), size };
  frames[id] = frame;

  const px = size > 330 ? 1024 : 512;
  const k = px / size;
  const line = (n: number) => (n / k).toFixed(3); // strokes in pixels of the picture
  const shape = m.sketch ? soft : ring;
  const floor = m.floor.map(shape).join('');
  // Rooms that are on another floor or off the route, unless they stick out of the picture.
  const inside = ([x, y]: number[]) => x > frame.x && x < frame.x + size && y > frame.y && y < frame.y + size;
  const other = (m.other ?? []).filter((o: number[]) => pairs(o).every(inside)).map(ring).join('');
  const dots = triples(m.dots).map((p: number[]) => `M${p[0]} ${p[1]}h.01`).join('');
  const extra = (list: number[][] | undefined, fill: string, alpha: number) =>
    (list?.length ? `<path d="${list.map(shape).join('')}" fill="${fill}" fill-opacity="${alpha}" stroke="${INK}" stroke-opacity=".55" stroke-width="${line(1.6)}"/>` : '');
  const svg = `<svg xmlns="http://www.w3.org/2000/svg" width="${px}" height="${px}" viewBox="${frame.x} ${frame.y} ${size} ${size}" stroke-linejoin="round" stroke-linecap="round">
    ${other ? `<path d="${other}" fill="${INK}" fill-opacity=".05" stroke="${INK}" stroke-opacity=".2" stroke-width="${line(1.4)}" fill-rule="evenodd"/>` : ''}
    <path d="${floor}" fill="none" stroke="${INK}" stroke-opacity=".1" stroke-width="${line(15)}"/>
    <path d="${floor}" fill="${INK}" fill-opacity=".2" stroke="${INK}" stroke-opacity=".85" stroke-width="${line(2.6)}" fill-rule="evenodd"/>
    ${extra(m.pools, '#1f5a66', 0.5)}${extra(m.tar, '#120a05', 0.7)}
    ${dots ? `<path d="${dots}" fill="none" stroke="#5c1206" stroke-opacity=".5" stroke-width="${line(Math.max(3.4, 3.2 * k))}"/>` : ''}
  </svg>`;
  const { data } = await sharp(Buffer.from(svg)).ensureAlpha().raw().toBuffer({ resolveWithObject: true });
  const file = tga(data, px, px);
  writeFileSync(join(out, `${id}.tga`), file);
  console.log(`${id}.tga ${px} px, ${size} yards, ${(file.length / 1024).toFixed(0)} KB`);
}
writeFileSync(join(here, 'maps.json'), `${JSON.stringify({ frames }, null, 2)}\n`);
