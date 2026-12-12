// Checks the built site in dist/ before it is published:
// - every internal link and image points at a file that exists
// - every image has alt text (empty alt is fine for decoration)
// - pages and files stay inside a size budget, so the site stays fast
// Run after `npm run build`:  npm run check
import { readFileSync, readdirSync, statSync, existsSync } from 'node:fs';
import { join, relative } from 'node:path';

const dist = new URL('../dist/', import.meta.url).pathname;
const base = '/parchord/site/';
const budgets = { html: 120_000, js: 20_000, image: 80_000, font: 30_000 };
const problems = [];

const files = [];
(function walk(dir) {
  for (const name of readdirSync(dir)) {
    const p = join(dir, name);
    if (statSync(p).isDirectory()) walk(p); else files.push(p);
  }
})(dist);

function resolve(url) {
  const path = url.split('#')[0].split('?')[0];
  if (!path.startsWith(base)) return null;
  const rest = path.slice(base.length);
  const file = join(dist, rest);
  if (rest === '' || rest.endsWith('/')) return join(file, 'index.html');
  return file;
}

for (const f of files) {
  const size = statSync(f).size;
  const rel = relative(dist, f);
  const kind = f.endsWith('.html') ? 'html' : f.endsWith('.js') ? 'js' : /\.(webp|png|jpg|svg)$/.test(f) ? 'image' : f.endsWith('.woff2') ? 'font' : null;
  if (kind && size > budgets[kind]) problems.push(`${rel} is ${size} bytes, over the ${kind} budget of ${budgets[kind]}`);
  if (!f.endsWith('.html')) continue;
  const html = readFileSync(f, 'utf8');
  for (const m of html.matchAll(/\s(?:href|src)="([^"]+)"/g)) {
    const target = resolve(m[1]);
    if (target && !existsSync(target)) problems.push(`${rel}: ${m[1]} does not exist`);
  }
  for (const m of html.matchAll(/srcset="([^"]+)"/g)) {
    for (const part of m[1].split(',')) {
      const url = part.trim().split(/\s+/)[0];
      const target = resolve(url);
      if (target && !existsSync(target)) problems.push(`${rel}: ${url} does not exist`);
    }
  }
  for (const m of html.matchAll(/<img\b[^>]*>/g)) {
    if (!/\salt(=|[\s>])/.test(m[0])) problems.push(`${rel}: an image has no alt attribute`);
  }
  if (!/<title>[^<]+<\/title>/.test(html)) problems.push(`${rel}: no title`);
  if (/>[^<]*\b(Invalid Date|undefined|NaN)\b/.test(html)) problems.push(`${rel}: shows a broken value (Invalid Date, undefined or NaN)`);
}

for (const page of ['index.html', 'privacy/index.html', 'terms/index.html', 'support/index.html', 'download/index.html']) {
  if (!existsSync(join(dist, page))) problems.push(`missing page ${page}`);
}

if (problems.length) {
  console.error(problems.join('\n'));
  process.exit(1);
}
console.log(`Checked ${files.length} files: links, images and size budgets are fine.`);
