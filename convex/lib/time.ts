/** Epoch ms for a wall-clock date and time in an IANA time zone (no external tz library). */
export function zonedEpoch(iso: string, hhmm: string | null | undefined, timeZone: string | undefined): number {
  const [y, m, d] = iso.split("-").map(Number);
  const [hh, mm] = (hhmm || "09:00").split(":").map(Number);
  const guess = Date.UTC(y, m - 1, d, hh, mm || 0);
  // Offset of the zone at that instant, then correct once more around DST edges.
  const offset = (at: number) => {
    try {
      const parts = new Intl.DateTimeFormat("en-US", {
        timeZone: timeZone || "UTC", hourCycle: "h23",
        year: "numeric", month: "2-digit", day: "2-digit", hour: "2-digit", minute: "2-digit", second: "2-digit",
      }).formatToParts(new Date(at));
      const g = (t: string) => Number(parts.find((p) => p.type === t)?.value);
      return Date.UTC(g("year"), g("month") - 1, g("day"), g("hour"), g("minute"), g("second")) - at;
    } catch {
      return 0;
    }
  };
  const first = guess - offset(guess);
  return guess - offset(first);
}
