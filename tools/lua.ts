// Values as Lua source.

/** The game writes apostrophes straight, and so does its chat. */
export const plain = (s: string): string => s.replace(/[’‘]/g, "'").replace(/[“”]/g, '"').replace(/[−–]/g, '-');

const WORDS = new Set(['and', 'break', 'do', 'else', 'elseif', 'end', 'false', 'for', 'function', 'if', 'in', 'local', 'nil', 'not', 'or', 'repeat', 'return', 'then', 'true', 'until', 'while']);
const key = (k: string): string => (/^[A-Za-z_]\w*$/.test(k) && !WORDS.has(k) ? k : /^\d+$/.test(k) ? `[${k}]` : `[${JSON.stringify(k)}]`);
const WIDTH = 150;

export function lua(v: unknown, depth = 0): string {
  if (typeof v === 'string') return JSON.stringify(plain(v));
  if (typeof v === 'number') {
    if (!Number.isFinite(v)) throw new Error('Not a number');
    return String(v);
  }
  if (typeof v === 'boolean') return String(v);
  if (v === null || typeof v !== 'object') throw new Error(`Can't write ${String(v)}`);
  const items = Array.isArray(v)
    ? v.map((x) => lua(x, depth + 1))
    : Object.entries(v).filter(([, x]) => x !== undefined).map(([k, x]) => `${key(k)} = ${lua(x, depth + 1)}`);
  if (!items.length) return '{}';
  const line = `{ ${items.join(', ')} }`;
  if (line.length + depth * 2 <= WIDTH && !line.includes('\n')) return line;
  const pad = '  '.repeat(depth + 1);
  // Long lists of numbers fill whole lines.
  if (Array.isArray(v) && v.every((x) => typeof x === 'number')) {
    const rows: string[] = [''];
    for (const x of items) {
      if (rows[rows.length - 1].length + x.length + pad.length > WIDTH) rows.push('');
      rows[rows.length - 1] += `${rows[rows.length - 1] ? ' ' : ''}${x},`;
    }
    return `{\n${rows.map((r) => pad + r).join('\n')}\n${'  '.repeat(depth)}}`;
  }
  return `{\n${items.map((x) => `${pad}${x},`).join('\n')}\n${'  '.repeat(depth)}}`;
}
