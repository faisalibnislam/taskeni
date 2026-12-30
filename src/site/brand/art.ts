import "server-only";
import { readFileSync } from "node:fs";
import { join } from "node:path";
import { groupArt, type LogoArt } from "./artParse";

/** The official full logo, read from the file the site and the app ship, so the animation always draws the real artwork. */
export const LOGO_ART: LogoArt = groupArt(readFileSync(join(process.cwd(), "public/brand/taskeni-logo.svg"), "utf8"));
