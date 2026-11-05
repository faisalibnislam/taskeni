/*
 * Number totals and roll-ups: the sum or average of a number on each list header and in the Table
 * footer (boards.listTotals), and a parent task's subtasks added up in the task panel.
 *
 * Sources are an estimate (minutes), logged time (minutes), or a number or formula custom field.
 */
import { computeFormulas, fieldNumber, formulaProblem, type FieldDef } from "./formula";

export type TotalOp = "sum" | "avg";
export type ListTotals = { source: string; op: TotalOp };
export type NumberTask = {
  estimate?: number | null;
  timeLogs?: { minutes?: number }[] | null;
  custom?: Record<string, unknown> | null;
};

export const FIELD_TYPES = ["text", "number", "select", "date", "checkbox", "url", "formula"] as const;
export const MAX_FIELDS = 50;

export const loggedOf = (t: NumberTask) => (Array.isArray(t.timeLogs) ? t.timeLogs.reduce((n, l) => n + (l && typeof l.minutes === "number" ? l.minutes : 0), 0) : 0);

/** The numbers a board can total: estimate, logged time, then its number and formula fields. */
export function numberSources(fields: FieldDef[] | null | undefined) {
  return [
    { value: "estimate", label: "Estimate", minutes: true },
    { value: "logged", label: "Time logged", minutes: true },
    ...(fields || []).filter((f) => f.type === "number" || f.type === "formula").map((f) => ({ value: "field:" + f.id, label: f.name, minutes: false })),
  ];
}

/** One task's value for a source, or null when it has none. */
export function sourceValue(t: NumberTask, source: string, fields: FieldDef[], formulas?: Record<string, number | null>): number | null {
  if (source === "estimate") return typeof t.estimate === "number" && t.estimate > 0 ? t.estimate : null;
  if (source === "logged") { const m = loggedOf(t); return m > 0 ? m : null; }
  if (source.startsWith("field:")) {
    const f = fields.find((x) => x.id === source.slice(6));
    return f ? fieldNumber(t.custom, f, fields, formulas) : null;
  }
  return null;
}

/** Sum or average over the tasks that have a value. Average of nothing is null; a sum of nothing is 0. */
export function aggregate(tasks: NumberTask[], source: string, op: TotalOp, fields: FieldDef[]) {
  let sum = 0, n = 0;
  for (const t of tasks) {
    const v = sourceValue(t, source, fields);
    if (v === null) continue;
    sum += v; n++;
  }
  const value = op === "avg" ? (n ? sum / n : null) : sum;
  return { value: value === null ? null : Math.round(value * 1e6) / 1e6, count: n };
}

/** Minutes as "12h 30m", "45m" or "0m". Fractions (averages) round to the minute. */
export function fmtMinutes(m: number | null | undefined) {
  const r = Math.round(m || 0);
  if (!r) return "0m";
  const sign = r < 0 ? "−" : "";
  const a = Math.abs(r);
  const h = Math.floor(a / 60), mm = a % 60;
  return sign + (h ? h.toLocaleString("en-US") + "h" : "") + (h && mm ? " " : "") + (mm ? mm + "m" : "");
}

/** A number with thousands separators and at most two decimals: 1,234.5. */
export function fmtNumber(n: number | null | undefined) {
  if (n === null || n === undefined || !Number.isFinite(n)) return "";
  return n.toLocaleString("en-US", { maximumFractionDigits: 2 });
}

export function fmtSource(value: number | null, source: string) {
  if (value === null) return "—";
  return source === "estimate" || source === "logged" ? fmtMinutes(value) : fmtNumber(value);
}

/** A board's total setting, or null to clear it. Anything else is refused with a reason. */
export function cleanListTotals(x: unknown): ListTotals | null | { error: string } {
  if (x === null || x === undefined || x === "") return null;
  if (typeof x !== "object" || Array.isArray(x)) return { error: "That isn't a list total setting." };
  const o = x as Record<string, unknown>;
  const source = typeof o.source === "string" ? o.source : "";
  if (!(source === "estimate" || source === "logged" || /^field:[A-Za-z0-9_-]{1,100}$/.test(source))) return { error: "Totals can add up an estimate, logged time, or a number field." };
  if (o.op !== "sum" && o.op !== "avg") return { error: "Totals are a sum or an average." };
  return { source, op: o.op };
}

/**
 * A parent's subtasks added up: estimates, logged time, and each number or formula field.
 * Only what the subtasks have; zero when none of them do.
 */
export function rollup(subs: NumberTask[], fields: FieldDef[] | null | undefined) {
  const fs = (fields || []).filter((f) => f.type === "number" || f.type === "formula");
  const out = { estimate: 0, logged: 0, fields: {} as Record<string, number>, counted: {} as Record<string, number> };
  for (const s of subs) {
    if (typeof s.estimate === "number" && s.estimate > 0) out.estimate += s.estimate;
    out.logged += loggedOf(s);
    const formulas = computeFormulas(s.custom, fs);
    for (const f of fs) {
      const v = fieldNumber(s.custom, f, fs, formulas);
      if (v === null) continue;
      out.fields[f.id] = Math.round(((out.fields[f.id] || 0) + v) * 1e6) / 1e6;
      out.counted[f.id] = (out.counted[f.id] || 0) + 1;
    }
  }
  return out;
}

/**
 * boards.fields as the server stores it: a bounded list of { id, name, type, options, expr? }.
 * Unknown types become text, so a field from an older client still saves. Formula fields are
 * checked (syntax, references, loops) when they're new or their formula changed, so a board whose
 * formula lost a field (it then shows empty) still saves; `problem` says why when one isn't valid.
 */
export function cleanFields(x: unknown, before?: FieldDef[] | null): { fields: FieldDef[]; problem: string | null } {
  if (!Array.isArray(x)) return { fields: [], problem: null };
  const str = (s: unknown, max: number) => (typeof s === "string" ? s.slice(0, max) : "");
  const seen = new Set<string>();
  const fields: FieldDef[] = [];
  for (const raw of x.slice(0, MAX_FIELDS)) {
    if (!raw || typeof raw !== "object") continue;
    const r = raw as Record<string, unknown>;
    const id = str(r.id, 100);
    if (!id || seen.has(id)) continue;
    seen.add(id);
    const type = (FIELD_TYPES as readonly string[]).includes(r.type as string) ? (r.type as string) : "text";
    const f: FieldDef = {
      id,
      name: str(r.name, 200).trim() || "Field",
      type,
      options: Array.isArray(r.options) ? r.options.filter((o): o is string => typeof o === "string").slice(0, 100).map((o) => o.slice(0, 200)) : [],
    };
    if (type === "formula") f.expr = str(r.expr, 1000);
    fields.push(f);
  }
  const was = new Map((before || []).filter((f) => f && f.type === "formula").map((f) => [f.id, f.expr]));
  for (const f of fields) {
    if (f.type !== "formula" || was.get(f.id) === f.expr) continue;
    const problem = formulaProblem(f, fields);
    if (problem) return { fields, problem: `${f.name}: ${problem}` };
  }
  return { fields, problem: null };
}
