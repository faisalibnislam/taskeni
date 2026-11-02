/*
 * Times in the Keni AI chat, in the viewer's own clock:
 *   dayDivider  between messages when the day changes: Today, Yesterday, a weekday within the last
 *               week (Monday), else Mon 28 Oct (with the year when it isn't this year).
 *   msgTime     each message's time, shown on hover or focus: 9:13 AM.
 *   chatStamp   a chat's last update in Recent chats: 9:13 AM today, Yesterday, Mon, 28 Oct (2025).
 */
import { DOW, DOW_LONG, MON, fmtTime } from '@/shared/core';

const DAY = 86400e3;
const midnight = (ms) => { const d = new Date(ms); d.setHours(0, 0, 0, 0); return d.getTime(); };
/** Whole calendar days from `ms` to `now` (0 = today, 1 = yesterday). */
const daysAgo = (ms, now) => Math.round((midnight(now) - midnight(ms)) / DAY);
const pad = (n) => String(n).padStart(2, '0');

export const sameDay = (a, b) => midnight(a) === midnight(b);

export function msgTime(ms) {
  const d = new Date(ms);
  return fmtTime(pad(d.getHours()) + ':' + pad(d.getMinutes()));
}

function dateLabel(ms, now, withDow) {
  const d = new Date(ms);
  const year = d.getFullYear() !== new Date(now).getFullYear() ? ' ' + d.getFullYear() : '';
  return (withDow ? DOW[d.getDay()] + ' ' : '') + d.getDate() + ' ' + MON[d.getMonth()] + year;
}

export function dayDivider(ms, now = Date.now()) {
  const n = daysAgo(ms, now);
  if (n <= 0) return 'Today';
  if (n === 1) return 'Yesterday';
  if (n < 7) return DOW_LONG[new Date(ms).getDay()];
  return dateLabel(ms, now, true);
}

export function chatStamp(ms, now = Date.now()) {
  if (!ms) return '';
  const n = daysAgo(ms, now);
  if (n <= 0) return msgTime(ms);
  if (n === 1) return 'Yesterday';
  if (n < 7) return DOW[new Date(ms).getDay()];
  return dateLabel(ms, now, false);
}
