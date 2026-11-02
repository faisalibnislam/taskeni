import { describe, expect, test } from 'vitest';
import { chatStamp, dayDivider, msgTime, sameDay } from './chatTime';

// Local times, so the tests hold in any time zone. Fri 1 Nov 2024 is "now".
const at = (y, m, d, h = 12, min = 0) => new Date(y, m - 1, d, h, min).getTime();
const now = at(2024, 11, 1, 15, 30);

describe('Keni AI chat times', () => {
  test('day dividers', () => {
    expect(dayDivider(at(2024, 11, 1, 0, 5), now)).toBe('Today');
    expect(dayDivider(at(2024, 10, 31, 23, 59), now)).toBe('Yesterday');
    expect(dayDivider(at(2024, 10, 28), now)).toBe('Monday');
    expect(dayDivider(at(2024, 10, 25), now)).toBe('Fri 25 Oct');
    expect(dayDivider(at(2023, 12, 30), now)).toBe('Sat 30 Dec 2023');
  });
  test('message times', () => {
    expect(msgTime(at(2024, 11, 1, 9, 13))).toBe('9:13 AM');
    expect(msgTime(at(2024, 11, 1, 0, 5))).toBe('12:05 AM');
    expect(msgTime(at(2024, 11, 1, 13, 0))).toBe('1:00 PM');
    expect(sameDay(at(2024, 11, 1, 0, 1), at(2024, 11, 1, 23, 59))).toBe(true);
  });
  test('chat list stamps', () => {
    expect(chatStamp(at(2024, 11, 1, 9, 13), now)).toBe('9:13 AM');
    expect(chatStamp(at(2024, 10, 31), now)).toBe('Yesterday');
    expect(chatStamp(at(2024, 10, 28), now)).toBe('Mon');
    expect(chatStamp(at(2024, 10, 25), now)).toBe('25 Oct');
    expect(chatStamp(at(2023, 10, 28), now)).toBe('28 Oct 2023');
    expect(chatStamp(0, now)).toBe('');
  });
});
