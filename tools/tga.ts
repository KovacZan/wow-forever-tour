// Pictures the game can read: TGA with 32 bits, run-length encoded, bottom row first.

/** `rgba` is top row first, four bytes per pixel, alpha not multiplied. */
export function tga(rgba: Uint8Array, width: number, height: number): Buffer {
  const head = Buffer.alloc(18);
  head[2] = 10; // true color, run-length encoded
  head.writeUInt16LE(width, 12);
  head.writeUInt16LE(height, 14);
  head[16] = 32;
  head[17] = 8; // eight bits of alpha
  const px = new Uint32Array(width);
  const parts: Buffer[] = [head];
  // Fewer shades pack better, and nobody sees the difference.
  const coarse = (v: number) => Math.min(255, Math.round(v / 6) * 6);
  for (let y = height - 1; y >= 0; y--) {
    for (let x = 0; x < width; x++) {
      const i = (y * width + x) * 4;
      const a = coarse(rgba[i + 3]);
      px[x] = a ? ((a << 24) | (rgba[i] << 16) | (rgba[i + 1] << 8) | rgba[i + 2]) >>> 0 : 0;
    }
    const row = Buffer.alloc(width * 5);
    let n = 0;
    for (let x = 0; x < width;) {
      let run = 1;
      while (x + run < width && run < 128 && px[x + run] === px[x]) run++;
      if (run > 1) {
        row[n++] = 127 + run;
        n = row.writeUInt32LE(px[x], n);
        x += run;
        continue;
      }
      let raw = 1;
      while (x + raw < width && raw < 128 && (x + raw + 1 >= width || px[x + raw] !== px[x + raw + 1])) raw++;
      row[n++] = raw - 1;
      for (let i = 0; i < raw; i++) n = row.writeUInt32LE(px[x + i], n);
      x += raw;
    }
    parts.push(row.subarray(0, n));
  }
  return Buffer.concat(parts);
}
