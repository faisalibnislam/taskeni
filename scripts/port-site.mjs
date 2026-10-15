#!/usr/bin/env node
/*
 * Regenerates the marketing site's design-derived views from design-reference/:
 *   Taskeni App Mock.dc.html  → src/site/generated/mock/MockView.jsx
 *   Taskeni Landing.dc.html   → src/site/generated/landing/LandingView.jsx
 * then applies the site's fixes, so regenerating never loses them:
 *   - the embedded "Taskeni App Mock" becomes <AppMock> (src/site/AppMock.jsx);
 *   - the landing's own nav and footer are dropped (the site layout renders SiteNav/SiteFooter);
 *   - design links point at real URLs (sign up / sign in on app.taskeni.app, /compare/trello).
 *
 *   node scripts/port-site.mjs
 */
import fs from 'node:fs';
import { execFileSync } from 'node:child_process';

const APP = 'https://app.taskeni.app';
const run = (input, out, prefix) =>
  execFileSync(process.execPath, ['scripts/convert-dc.mjs', input, out, '--prefix', prefix, '--css', `${out}/hover.css`], { stdio: 'inherit' });

run('design-reference/Taskeni App Mock.dc.html', 'src/site/generated/mock', 'Mock');
run('design-reference/Taskeni Landing.dc.html', 'src/site/generated/landing', 'Landing');

function patch(file, fn) {
  const before = fs.readFileSync(file, 'utf8');
  const after = fn(before);
  fs.writeFileSync(file, after);
}

const cut = (s, startMarker, endMarker) => {
  const i = s.indexOf(startMarker);
  if (i < 0) throw new Error('marker not found: ' + startMarker);
  const j = s.indexOf(endMarker, i);
  if (j < 0) throw new Error('end marker not found: ' + endMarker);
  return s.slice(0, i) + s.slice(j + endMarker.length);
};

patch('src/site/generated/landing/LandingView.jsx', (s) => {
  s = s.replace("import { DS } from '@/ds';", "import { DS } from '@/ds';\nimport { AppMock } from '@/site/AppMock';\nimport './hover.css';");
  s = s.replace(/<dc-import name="Taskeni App Mock" /g, '<AppMock ');
  s = cut(s, '<nav aria-label="Main"', '</nav>');
  s = cut(s, '<footer', '</footer>');
  // The layout already renders <main id="main">.
  s = s.replace('<main id="main">', '<div>').replace('</main>', '</div>');
  // The landing's scroll progress bar stays; the fixed nav now comes from the layout.
  s = s.replace(/<a href="Taskeni%20Auth\.dc\.html"([^>]*)>(\s*)Sign in/g, `<a href="${APP}/signin"$1>$2Sign in`);
  s = s.replace(/<a href="Taskeni%20Auth\.dc\.html"/g, `<a href="${APP}/signup"`);
  s = s.replace(/href="Taskeni%20vs%20Trello\.dc\.html"/g, 'href="/compare/trello"');
  if (/<dc-import|href="[^"]*\.dc\.html/.test(s)) throw new Error("unconverted design reference left in LandingView");
  return s;
});

patch('src/site/generated/mock/MockView.jsx', (s) => {
  if (/<dc-import|href="[^"]*\.dc\.html/.test(s)) throw new Error("unconverted design reference left in MockView");
  return s;
});

console.log('site views regenerated');
