#!/usr/bin/env node
/*
 * Rasterises the brand mark (public/brand/taskeni-mark.svg) into the PWA / home-screen icons.
 *
 *   node scripts/make-icons.mjs
 *
 * Writes to public/icons/:
 *   icon.svg              the mark without its embedded C2PA metadata (manifest "any" SVG icon)
 *   icon-192.png          the mark as drawn (rounded yellow tile, transparent corners)
 *   icon-512.png
 *   icon-maskable-512.png full-bleed yellow, glyph shrunk inside the 80% maskable safe zone
 *   apple-touch-icon.png  180 px, full-bleed yellow, no alpha (iOS rounds the corners itself)
 *   badge-96.png          glyph only, black on transparent (Android uses the alpha as a mask)
 *
 * Uses sharp, which ships with Next.js. Re-run whenever the brand mark changes.
 */
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import sharp from 'sharp';

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const src = fs.readFileSync(path.join(root, 'public/brand/taskeni-mark.svg'), 'utf8');
const outDir = path.join(root, 'public/icons');
fs.mkdirSync(outDir, { recursive: true });

// Pull the tile colour and glyph paths out of the brand file so the icons track it.
const tile = /<rect[^>]*fill="([^"]+)"/.exec(src)?.[1] ?? '#FBE77C';
const ds = [...src.matchAll(/<path\b[^>]*\bd="([^"]+)"/g)].map((m) => m[1]);
if (!ds.length) throw new Error('No <path> found in taskeni-mark.svg');
// The mark is drawn as an outline ring plus a second path that fills the ring's hole exactly, which
// leaves a faint anti-aliased seam when rasterised. Their union is just the ring's outer contour, so
// draw that alone (the first subpath of the longest path).
const outer = ds.reduce((a, b) => (b.length > a.length ? b : a)).split(/(?<=Z)\s*(?=M)/i)[0];
const glyph = `<path d="${outer}" fill="#000"/>`;
// The glyph's bounding box in the 512 viewBox (from the path data), used to centre it when scaled.
const GLYPH_CX = (101.051 + 413.283) / 2;
const GLYPH_CY = (115.696 + 395.123) / 2;

const svg = (body) => `<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">${body}</svg>`;
const scaledGlyph = (scale) =>
  `<g transform="translate(256 256) scale(${scale}) translate(${-GLYPH_CX} ${-GLYPH_CY})">${glyph}</g>`;

const markSvg = svg(`<rect width="512" height="512" rx="117.16" fill="${tile}"/>${glyph}`);
// Glyph diagonal is ~419/512; at 0.8 it is ~335, well inside the 409.6 px safe-zone circle.
const maskableSvg = svg(`<rect width="512" height="512" fill="${tile}"/>${scaledGlyph(0.8)}`);
const appleSvg = svg(`<rect width="512" height="512" fill="${tile}"/>${scaledGlyph(0.86)}`);
const badgeSvg = svg(scaledGlyph(1.4));

// Rasterise at 4x (2048 px) and downsample, for clean edges at every size.
const png = (s, size) => sharp(Buffer.from(s), { density: 288 }).resize(size, size).png({ compressionLevel: 9 });

fs.writeFileSync(path.join(outDir, 'icon.svg'), markSvg + '\n');
await png(markSvg, 192).toFile(path.join(outDir, 'icon-192.png'));
await png(markSvg, 512).toFile(path.join(outDir, 'icon-512.png'));
await png(maskableSvg, 512).toFile(path.join(outDir, 'icon-maskable-512.png'));
await png(appleSvg, 180).flatten({ background: tile }).removeAlpha().toFile(path.join(outDir, 'apple-touch-icon.png'));
await png(badgeSvg, 96).toFile(path.join(outDir, 'badge-96.png'));

for (const f of fs.readdirSync(outDir).sort()) {
  const p = path.join(outDir, f);
  const meta = f.endsWith('.png') ? await sharp(p).metadata() : null;
  console.log(`${f.padEnd(24)} ${String(fs.statSync(p).size).padStart(6)} B${meta ? `  ${meta.width}x${meta.height} alpha=${meta.hasAlpha}` : ''}`);
}
