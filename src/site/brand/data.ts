/*
 * What the /brand page documents, in one place. Every value here is copied from the file named in
 * `from`; brand.test.ts reads those files and fails if a color changes there and not here.
 */

export const SECTIONS = [
  { id: "overview", label: "Overview" },
  { id: "voice", label: "Voice" },
  { id: "logo", label: "Logo" },
  { id: "colors", label: "Colors" },
  { id: "typography", label: "Typography" },
  { id: "visual-language", label: "Visual language" },
  { id: "motion", label: "Motion" },
  { id: "applications", label: "Applications" },
] as const;

/* ───────── color ───────── */

export type Color = { name: string; hex: string; token: string; role: string; from: string };

const FRAME = "src/site/frame.css";
const SKIN = "src/styles/skin.css";
const TAILOR = "src/site/landing/tailor/tailor.css";

export const BRAND_COLORS: Color[] = [
  { name: "Yellow", hex: "#F8E77F", token: "--tl-sun", from: FRAME, role: "The logo tile, Start free, Keni AI and the website footer. Text on it is always Ink." },
  { name: "Ink", hex: "#1E2120", token: "--tl-ink", from: FRAME, role: "Text, the main button in the app, and dark panels on the website." },
  { name: "Sage", hex: "#EEF0EE", token: "--surface-page", from: SKIN, role: "The app’s background, and the panels on website pages." },
  { name: "White", hex: "#FFFFFF", token: "--surface-default", from: SKIN, role: "Cards in the app, and the page behind the website’s panels." },
];

export const SUPPORT_COLORS: Color[] = [
  { name: "Muted sage", hex: "#E3E7E4", token: "--surface-muted", from: SKIN, role: "Board columns, view switches and chips." },
  { name: "Sidebar sage", hex: "#D6DBD7", token: "--surface-default", from: SKIN, role: "The app’s sidebar in the light theme." },
  { name: "Deep sage", hex: "#C3CBC5", token: "--tk-hero", from: SKIN, role: "The At a glance panel on Home in the app." },
  { name: "Soft yellow", hex: "#FBF3BF", token: ".tl-card-sun", from: TAILOR, role: "Large website panels behind product screens." },
  { name: "Soft blue", hex: "#DCEDEF", token: ".tl-card-blue", from: TAILOR, role: "Large website panels behind product screens." },
  { name: "Blush", hex: "#F7E6DE", token: "--tl-blush", from: FRAME, role: "The closing panel on the home page, and selected text." },
  { name: "Terracotta", hex: "#CF7656", token: "--red-500", from: SKIN, role: "Highlights such as the focus glow. It never colors text." },
];

export const CHART_COLORS: Color[] = [
  { name: "Clay", hex: "#E3A58C", token: "--data-1", from: SKIN, role: "" },
  { name: "Blue", hex: "#A9D0D4", token: "--data-2", from: SKIN, role: "" },
  { name: "Green", hex: "#B4D18E", token: "--data-3", from: SKIN, role: "" },
  { name: "Sand", hex: "#E2C680", token: "--data-4", from: SKIN, role: "" },
  { name: "Pink", hex: "#E6B8C4", token: "--data-5", from: SKIN, role: "" },
  { name: "Lavender", hex: "#C9C3E3", token: "--data-6", from: SKIN, role: "" },
];

export type Pair = { fg: string; bg: string };
export type Status = { name: string; use: string; fgToken: string; bgToken: string; light: Pair; dark: Pair };

/** Colors that carry a meaning in the app. They aren't brand colors. */
export const STATUS_COLORS: Status[] = [
  { name: "Success", use: "Done, saved, visible to the workspace", fgToken: "--text-success", bgToken: "--surface-success-subtle", light: { fg: "#4F6A2E", bg: "#EEF4E6" }, dark: { fg: "#B5D38C", bg: "#1D2519" } },
  { name: "Information", use: "Neutral notices", fgToken: "--text-info", bgToken: "--surface-info-subtle", light: { fg: "#36707A", bg: "#EAF3F4" }, dark: { fg: "#9FD0D5", bg: "#162527" } },
  { name: "Warning", use: "Due soon", fgToken: "--text-warning", bgToken: "--surface-warning-subtle", light: { fg: "#7A5A12", bg: "#F8F1DF" }, dark: { fg: "#E3C987", bg: "#2A2414" } },
  { name: "Error", use: "Overdue, failed, can’t be undone", fgToken: "--text-danger", bgToken: "--surface-danger-subtle", light: { fg: "#A23F28", bg: "#FBEDE8" }, dark: { fg: "#F2AE97", bg: "#2E1D17" } },
];

export const THEME_COLORS: { name: string; token: string; light: string; dark: string }[] = [
  { name: "Page", token: "--surface-page", light: "#EEF0EE", dark: "#121514" },
  { name: "Card", token: "--surface-raised", light: "#FFFFFF", dark: "#1A1E1C" },
  { name: "Board column", token: "--tk-column", light: "#E3E7E4", dark: "#0E100F" },
  { name: "Text", token: "--text-primary", light: "#1E2120", dark: "#EEF2EF" },
  { name: "Secondary text", token: "--text-secondary", light: "#4F5652", dark: "#BFC6C1" },
  { name: "Main button", token: "--surface-accent", light: "#1E2120", dark: "#EEF2EF" },
];

export const CONTRAST_PAIRS: { sample: string; where: string; fg: string; bg: string }[] = [
  { sample: "Start free", where: "Ink on Yellow", fg: "#1E2120", bg: "#F8E77F" },
  { sample: "Task management for the whole team", where: "White on Ink", fg: "#FFFFFF", bg: "#1E2120" },
  { sample: "Content calendar", where: "Ink on Sage", fg: "#1E2120", bg: "#EEF0EE" },
  { sample: "Every plan has every view", where: "Secondary text on Sage", fg: "#4F5652", bg: "#EEF0EE" },
  { sample: "14-day free trial", where: "Yellow on Ink", fg: "#F8E77F", bg: "#1E2120" },
  { sample: "Content calendar", where: "Dark theme text on page", fg: "#EEF2EF", bg: "#121514" },
];

const channels = (hex: string) => [1, 3, 5].map((i) => parseInt(hex.slice(i, i + 2), 16));

/** "#F8E77F" → "248, 231, 127" */
export const rgb = (hex: string) => channels(hex).join(", ");

function luminance(hex: string) {
  const [r, g, b] = channels(hex).map((v) => {
    const c = v / 255;
    return c <= 0.04045 ? c / 12.92 : ((c + 0.055) / 1.055) ** 2.4;
  });
  return 0.2126 * r + 0.7152 * g + 0.0722 * b;
}

/** WCAG contrast ratio between two opaque colors, from 1 to 21. */
export function contrast(a: string, b: string) {
  const [hi, lo] = [luminance(a), luminance(b)].sort((x, y) => y - x);
  return (hi + 0.05) / (lo + 0.05);
}

/** One decimal, rounded down, so a ratio never reads better than it is. */
export const ratioText = (a: string, b: string) => (Math.floor(contrast(a, b) * 10) / 10).toFixed(1) + ":1";
