/*
 * Every IANA time zone the browser knows (Intl.supportedValuesOf), sorted by UTC offset, each with
 * its current offset ("GMT+5:30") for display and search. Falls back to a short list on very old
 * browsers. Workspaces store the zone name ("Asia/Dhaka").
 */

const FALLBACK = [
  "UTC", "Pacific/Honolulu", "America/Anchorage", "America/Los_Angeles", "America/Denver", "America/Chicago", "America/New_York",
  "America/Halifax", "America/Sao_Paulo", "Atlantic/Azores", "Europe/London", "Europe/Paris", "Europe/Berlin", "Africa/Lagos",
  "Africa/Cairo", "Africa/Johannesburg", "Europe/Istanbul", "Europe/Moscow", "Asia/Dubai", "Asia/Karachi", "Asia/Kolkata",
  "Asia/Kathmandu", "Asia/Dhaka", "Asia/Bangkok", "Asia/Jakarta", "Asia/Singapore", "Asia/Shanghai", "Asia/Hong_Kong",
  "Asia/Tokyo", "Asia/Seoul", "Australia/Adelaide", "Australia/Sydney", "Pacific/Auckland",
];

export type TimeZoneOption = { value: string; label: string; hint: string; keywords: string; offset: number };

function offsetOf(zone: string, at: Date): { text: string; minutes: number } {
  try {
    const part = new Intl.DateTimeFormat("en-US", { timeZone: zone, timeZoneName: "shortOffset" }).formatToParts(at).find((p) => p.type === "timeZoneName");
    const text = part ? part.value : "GMT";
    const m = /GMT([+-])(\d{1,2})(?::(\d{2}))?/.exec(text);
    const minutes = m ? (m[1] === "-" ? -1 : 1) * (Number(m[2]) * 60 + Number(m[3] || 0)) : 0;
    return { text: text === "GMT" ? "GMT+0" : text, minutes };
  } catch {
    return { text: "GMT+0", minutes: 0 };
  }
}

let cache: TimeZoneOption[] | null = null;

/** All time zones as select options, sorted west to east. Includes `extra` if it isn't listed. */
export function timeZoneOptions(extra?: string | null): TimeZoneOption[] {
  if (!cache) {
    let zones: string[] = [];
    try {
      const intl = Intl as unknown as { supportedValuesOf?: (key: string) => string[] };
      zones = intl.supportedValuesOf ? intl.supportedValuesOf("timeZone") : [];
    } catch { /* old browser */ }
    if (!zones.length) zones = FALLBACK;
    if (!zones.includes("UTC")) zones = ["UTC", ...zones];
    const now = new Date();
    cache = zones
      .map((z) => {
        const o = offsetOf(z, now);
        const label = z.replace(/_/g, " ");
        return { value: z, label, hint: o.text, keywords: o.text + " " + label.split("/").join(" "), offset: o.minutes };
      })
      .sort((a, b) => a.offset - b.offset || a.label.localeCompare(b.label));
  }
  if (extra && !cache.some((o) => o.value === extra)) {
    const o = offsetOf(extra, new Date());
    return [{ value: extra, label: extra.replace(/_/g, " "), hint: o.text, keywords: o.text, offset: o.minutes }, ...cache];
  }
  return cache;
}

/** This device's time zone, for new workspaces. */
export function guessTimeZone(): string {
  try {
    return Intl.DateTimeFormat().resolvedOptions().timeZone || "UTC";
  } catch {
    return "UTC";
  }
}
