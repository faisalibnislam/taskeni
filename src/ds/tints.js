/*
 * Tone names used across Taskeni data (label tones, avatar colors, calendar event tones) mapped to
 * the shared tint family in src/styles/tokens/tints.css. Older names from the design prototype
 * (teal, orange, melon, leaf, danger, amber) are aliases, so every tone resolves to a real color.
 */
const ALIASES = {
  gray: 'gray', neutral: 'gray',
  amber: 'yellow', yellow: 'yellow', melon: 'yellow',
  leaf: 'green', green: 'green', teal: 'green',
  blue: 'blue',
  orange: 'peach', peach: 'peach',
  pink: 'pink',
  lavender: 'lavender', purple: 'lavender',
  danger: 'red', red: 'red',
};

export function tintName(tone) {
  return ALIASES[tone] || 'gray';
}

/** [fill, ink, dot, solid] CSS values for a tone. */
export function tint(tone) {
  const n = tintName(tone);
  return [`var(--tint-${n}-bg)`, `var(--tint-${n}-fg)`, `var(--tint-${n}-dot)`, `var(--tint-${n}-solid)`];
}
