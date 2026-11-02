import { describe, expect, test } from 'vitest';
import { atWordStart, pushRecent, RECENT_MAX } from './searchMatch';

describe('search palette', () => {
  test('hidden keywords match from the start of a word only', () => {
    expect(atWordStart('keni ai assistant ask', 'ask')).toBe(true);
    expect(atWordStart('keni ai assistant ask', 'assis')).toBe(true);
    expect(atWordStart('keni ai assistant ask', 'sk')).toBe(false);
    expect(atWordStart('cycle time throughput', 'put')).toBe(false);
    expect(atWordStart('workspace switch', 'workspace sw')).toBe(true);
  });
  test('recent searches put the latest first, without repeats, capped', () => {
    expect(pushRecent(['Bug', 'launch'], 'Launch')).toEqual(['Launch', 'Bug']);
    const many = Array.from({ length: 10 }, (_, i) => 'q' + i);
    expect(pushRecent(many, 'new')).toHaveLength(RECENT_MAX);
    expect(pushRecent(many, 'new')[0]).toBe('new');
  });
});
