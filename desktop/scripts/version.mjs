#!/usr/bin/env node
// Prints the `tauri build --config` override with the app's version, from the repository's VERSION.
// `--no-updater-artifacts`: also turn off the updater signatures (CI builds; the release script signs
// the installers on the owner's Mac, so the private key never leaves it).
// VERSION is MAJOR.UPDATE.PATCH with a zero-padded PATCH (1.3.07); Tauri, the updater and MSI need
// SemVer without leading zeros (1.3.7). The padding never changes the order (07 < 10 < 100), so
// updates still compare correctly. MSI also caps MAJOR and UPDATE at 255 and PATCH at 65535.
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';

const file = fileURLToPath(new URL('../../VERSION', import.meta.url));
const raw = readFileSync(file, 'utf8').trim();
const m = /^(0|[1-9]\d*)\.(0|[1-9]\d*)\.(\d{2,})$/.exec(raw);
if (!m) {
  console.error(`VERSION "${raw}" isn't MAJOR.UPDATE.PATCH (for example 1.3.07).`);
  process.exit(1);
}
const [major, update, patch] = [Number(m[1]), Number(m[2]), Number(m[3])];
if (major > 255 || update > 255 || patch > 65535) {
  console.error(`VERSION "${raw}" is too large for a Windows installer (255.255.65535).`);
  process.exit(1);
}
const config = { version: `${major}.${update}.${patch}` };
if (process.argv.includes('--no-updater-artifacts')) config.bundle = { createUpdaterArtifacts: false };
process.stdout.write(JSON.stringify(config) + '\n');
