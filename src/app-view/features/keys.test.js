import { describe, expect, test } from 'vitest';
import { SHORTCUTS, comboOf, createMatcher, keyLabel } from './keys';

const ev = (key, mods = {}) => ({ key, metaKey: false, ctrlKey: false, altKey: false, shiftKey: false, ...mods });

describe('key combos', () => {
  test('normalises modifiers, symbols, and named keys', () => {
    expect(comboOf(ev('k', { metaKey: true }))).toBe('mod+k');
    expect(comboOf(ev('K', { ctrlKey: true, shiftKey: true }))).toBe('mod+shift+k');
    expect(comboOf(ev('?', { shiftKey: true }))).toBe('?');
    expect(comboOf(ev('X', { shiftKey: true }))).toBe('shift+x');
    expect(comboOf(ev('ArrowDown'))).toBe('arrowdown');
    expect(comboOf(ev('Enter', { metaKey: true }))).toBe('mod+enter');
  });

  test('labels read naturally on Mac and elsewhere', () => {
    expect(keyLabel('mod+k', true)).toBe('⌘K');
    expect(keyLabel('mod+k', false)).toBe('Ctrl+K');
    expect(keyLabel('g h', true)).toBe('G then H');
    expect(keyLabel('mod+enter', true)).toBe('⌘↩');
  });
});

describe('matcher', () => {
  test('single keys and two-key sequences', () => {
    let t = 0;
    const m = createMatcher(SHORTCUTS, { now: () => t });
    expect(m.feed(ev('j'))).toBe('next');
    expect(m.feed(ev('g'))).toBe('pending');
    t += 300;
    expect(m.feed(ev('h'))).toBe('goHome');
    expect(m.feed(ev('k', { metaKey: true }))).toBe('palette');
    expect(m.feed(ev('?', { shiftKey: true }))).toBe('help');
  });

  test('a slow second key starts over; unknown keys match nothing', () => {
    let t = 0;
    const m = createMatcher(SHORTCUTS, { now: () => t });
    expect(m.feed(ev('g'))).toBe('pending');
    t += 5000;
    expect(m.feed(ev('h'))).toBe(null);
    expect(m.feed(ev('z'))).toBe(null);
    expect(m.feed(ev('Shift', { shiftKey: true }))).toBe(null);
  });

  test('every shortcut id is unique and every key is bound once', () => {
    const ids = SHORTCUTS.map((s) => s.id);
    expect(new Set(ids).size).toBe(ids.length);
    const keys = SHORTCUTS.flatMap((s) => s.keys);
    expect(new Set(keys).size).toBe(keys.length);
  });
});
