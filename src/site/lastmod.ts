import LASTMOD from "./generated/lastmod.json";

/* Last commit dates of the site's source files, from src/site/generated/lastmod.json
   (written by `node scripts/site-lastmod.mjs`). Used for the sitemap's <lastmod>. */
const DATES = LASTMOD as Record<string, string>;

/** The newest date among files at these paths (a path ending in "/" is a folder), or undefined. */
export function modified(...paths: string[]): string | undefined {
  let newest: string | undefined;
  for (const [file, date] of Object.entries(DATES)) {
    if (paths.some((p) => (p.endsWith("/") ? file.startsWith(p) : file === p)) && (!newest || date > newest)) newest = date;
  }
  return newest;
}
