#!/usr/bin/env node
/*
 * Regenerates the app mock the marketing site shows, from design-reference/:
 *   Taskeni App Mock.dc.html  → src/site/generated/mock/MockView.jsx
 * (Its palette lives in src/site/mock.css.) The landing page itself is hand-written now
 * (src/site/landing/home/Home.jsx) and no longer generated from Taskeni Landing.dc.html.
 *
 *   node scripts/port-site.mjs
 */
import fs from 'node:fs';
import { execFileSync } from 'node:child_process';

const run = (input, out, prefix) =>
  execFileSync(process.execPath, ['scripts/convert-dc.mjs', input, out, '--prefix', prefix, '--css', `${out}/hover.css`], { stdio: 'inherit' });

run('design-reference/Taskeni App Mock.dc.html', 'src/site/generated/mock', 'Mock');

function patch(file, fn) {
  const before = fs.readFileSync(file, 'utf8');
  const after = fn(before);
  fs.writeFileSync(file, after);
}

patch('src/site/generated/mock/MockView.jsx', (s) => {
  if (/<dc-import|href="[^"]*\.dc\.html/.test(s)) throw new Error("unconverted design reference left in MockView");
  return s;
});

console.log('site views regenerated');
