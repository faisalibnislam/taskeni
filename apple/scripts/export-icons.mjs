#!/usr/bin/env node
// Exports the web icon set (DS.Icon) to apple/App/Resources/TKIcons.json for TKIcon on iPhone/iPad.
// Sources: ICONS in src/ds/icon/Icon.jsx, then the icons controller.jsx adds to DS.ICONS at render
// time (Object.assign(NS.ICONS, {...})), which win on a clash just as they do in the browser.
// Usage: node apple/scripts/export-icons.mjs
import { readFileSync, writeFileSync, mkdirSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import vm from 'node:vm';

const root = join(dirname(fileURLToPath(import.meta.url)), '..', '..');
const out = join(root, 'apple', 'App', 'Resources', 'TKIcons.json');

/** The object literal starting at the first `{` at or after `from`, matched with quotes and comments skipped. */
function objectLiteral(src, from, file) {
  const start = src.indexOf('{', from);
  if (start < 0) throw new Error(`No object literal in ${file}`);
  let depth = 0;
  for (let i = start; i < src.length; i++) {
    const c = src[i];
    if (c === '"' || c === "'" || c === '`') {
      for (i++; i < src.length && src[i] !== c; i++) if (src[i] === '\\') i++;
    } else if (c === '/' && src[i + 1] === '/') {
      i = src.indexOf('\n', i);
      if (i < 0) break;
    } else if (c === '/' && src[i + 1] === '*') {
      i = src.indexOf('*/', i + 2) + 1;
    } else if (c === '{') depth++;
    else if (c === '}' && --depth === 0) return src.slice(start, i + 1);
  }
  throw new Error(`Unbalanced object literal in ${file}`);
}

/** Evaluates a plain `{ 'name': '<svg markup>', ... }` literal (later duplicate keys win, as in JS). */
function iconMap(file, marker) {
  const src = readFileSync(join(root, file), 'utf8');
  const at = src.indexOf(marker);
  if (at < 0) throw new Error(`"${marker}" not found in ${file}`);
  const map = vm.runInNewContext('(' + objectLiteral(src, at + marker.length - 1, file) + ')', {});
  for (const [k, v] of Object.entries(map)) {
    if (typeof v !== 'string') throw new Error(`${file}: icon "${k}" is not a string`);
  }
  return map;
}

const icons = {
  ...iconMap('src/ds/icon/Icon.jsx', 'export const ICONS = {'),
  ...iconMap('src/app-view/controller.jsx', 'Object.assign(NS.ICONS, {'),
};

const sorted = Object.fromEntries(
  Object.keys(icons).sort().map((k) => [k, icons[k].replace(/>\s+</g, '><').trim()]),
);
mkdirSync(dirname(out), { recursive: true });
writeFileSync(out, JSON.stringify(sorted, null, 2) + '\n');
console.log(`Wrote ${Object.keys(sorted).length} icons to ${out.slice(root.length + 1)}`);
