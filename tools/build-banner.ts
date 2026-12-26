// Draws the banner of the README from the scenes and the fonts of the website.
//
//   node tools/build-banner.ts ../wow-forever-tour-website
//
// Needs the website with its node_modules (for sharp and the fonts). Writes .github/banner.jpg.
import { mkdirSync, writeFileSync } from 'node:fs';
import { createRequire } from 'node:module';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';

const here = dirname(fileURLToPath(import.meta.url));
const site = resolve(process.argv[2] ?? join(here, '../../wow-forever-tour-website'));
const out = join(here, '../.github');
const sharp = createRequire(join(site, 'package.json'))('sharp');
process.chdir(site); // the website finds its fonts from its own folder
const art = (name: string) => import(pathToFileURL(join(site, 'src/art', name)).href);
const { shot } = await art('cards.ts');
const { gatesBack, gatesFront, zeppelin } = await art('gates.ts');
const { write } = await art('letters.ts');

const [W, H] = [1600, 480];
const [NIGHT, CUT] = ['#16090c', '#3a0e12'];

// Every line stands on a darker copy of itself, like the title of the website.
const line = (text: string, y: number, size: number, fill: string, font = 'title') =>
  write(text, 72, y + (font === 'title' ? 4 : 2), { font, size, fill: CUT }) + write(text, 72, y, { font, size, fill });

const words = `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 ${W} ${H}" width="${W}" height="${H}">
  <defs><linearGradient id="shade"><stop offset="0" stop-color="${NIGHT}" stop-opacity=".88"/><stop offset=".5" stop-color="${NIGHT}" stop-opacity=".6"/><stop offset="1" stop-color="${NIGHT}" stop-opacity="0"/></linearGradient></defs>
  <rect width="1000" height="${H}" fill="url(#shade)"/>
  ${line('WoW Forever', 158, 84, '#ffd08a')}${line('Tour', 298, 158, '#fff1dc')}
  ${line('All twelve level 60 dungeons in one day,', 362, 31, '#fff0dd', 'text')}${line('planned inside the game', 402, 31, '#fff0dd', 'text')}
</svg>`;

const banner = await sharp(await shot(gatesBack(), W, H, 0.84))
  .composite([
    { input: await sharp(Buffer.from(zeppelin())).resize(180).png().toBuffer(), left: 590, top: 26 },
    { input: await shot(gatesFront(), W, H, 0.84) },
    { input: Buffer.from(words) },
  ])
  .jpeg({ quality: 88, mozjpeg: true, chromaSubsampling: '4:4:4' })
  .toBuffer();
mkdirSync(out, { recursive: true });
writeFileSync(join(out, 'banner.jpg'), banner);
console.log(`banner.jpg ${W} x ${H}, ${(banner.length / 1024).toFixed(0)} KB`);
