import type { Compare } from "../types";
import trello from "./trello";
import asana from "./asana";
import clickup from "./clickup";
import monday from "./monday";
import notion from "./notion";
import linear from "./linear";
import basecamp from "./basecamp";
import plane from "./plane";

export const COMPARES: Compare[] = [trello, asana, clickup, monday, notion, linear, basecamp, plane];
