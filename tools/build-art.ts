// Draws the small pictures the game doesn't have: the icon of the website, the two new dungeons, and a line, a dot and an
// arrow for the maps.
//
//   node tools/build-art.ts ../wow-forever-tour-website
//
// Needs the website with its node_modules (for sharp). Writes WoWForeverTour/Media/Art/*.tga.
import { mkdirSync, writeFileSync } from 'node:fs';
import { createRequire } from 'node:module';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';
import { tga } from './tga.ts';

const here = dirname(fileURLToPath(import.meta.url));
const site = resolve(process.argv[2] ?? join(here, '../../wow-forever-tour-website'));
const out = join(here, '../WoWForeverTour/Media/Art');
const sharp = createRequire(join(site, 'package.json'))('sharp');
const { VENUES } = await import(pathToFileURL(join(site, 'src/art/venues.ts')).href);
mkdirSync(out, { recursive: true });

async function save(name: string, picture: any, width: number, height: number): Promise<void> {
  const data = await picture.ensureAlpha().raw().toBuffer();
  const file = tga(data, width, height);
  writeFileSync(join(out, `${name}.tga`), file);
  console.log(`${name}.tga ${width} x ${height}, ${(file.length / 1024).toFixed(0)} KB`);
}

// For the minimap and the list of addons. Drawn four times as big first, for smooth edges.
await save('Icon', sharp(join(site, 'public/favicon.svg'), { density: (72 * 256) / 592 }).resize(64, 64), 64, 64);

// The part of the 1600 x 900 scene that still says something in a small row: 175 to 95, like the pictures of the game.
const CROP: Record<string, [left: number, top: number, width: number]> = { bmh: [560, 270, 980], sht: [500, 90, 1010] };
for (const [id, [left, top, width]] of Object.entries(CROP)) {
  const scene = sharp(Buffer.from(VENUES[id]())).resize(1600, 900);
  const cut = await scene.extract({ left, top, width, height: Math.round((width * 95) / 175) }).png().toBuffer();
  await save(id, sharp(cut).resize(256, 128, { fit: 'fill' }).sharpen(0.6), 256, 128);
}

// White shapes, colored in the game.
const shape = (size: number, body: string) =>
  sharp(Buffer.from(`<svg xmlns="http://www.w3.org/2000/svg" width="${size}" height="${size}" fill="#fff">${body}</svg>`));
await save('Line', shape(16, '<defs><linearGradient id="g" x2="0" y2="1"><stop offset="0" stop-color="#fff" stop-opacity="0"/><stop offset=".3" stop-color="#fff"/><stop offset=".7" stop-color="#fff"/><stop offset="1" stop-color="#fff" stop-opacity="0"/></linearGradient></defs><path d="M0 0H16V16H0Z" fill="url(#g)"/>'), 16, 16);
await save('Dot', shape(32, '<circle cx="16" cy="16" r="13"/>'), 32, 32);
await save('Arrow', shape(32, '<path d="M8 5L25 16L8 27L12.500 16Z"/>'), 32, 32);
