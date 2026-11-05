/*
 * Formula custom fields (Pro and Business): arithmetic over a task's other number fields, such as
 * `{Hours} * {Rate}`. A small recursive-descent parser and evaluator, with no eval or Function, so
 * an expression can only ever be numbers, field references, + − × ÷ and brackets.
 *
 * Values are worked out wherever they're shown (cards, Table, task, REST/MCP), never stored. A
 * result is empty (null) when a referenced field is empty, on division by zero, or when formulas
 * refer to each other in a loop (which formulaProblem refuses up front anyway).
 */

export type Node =
  | { k: "num"; v: number }
  | { k: "ref"; name: string }
  | { k: "neg"; a: Node }
  | { k: "op"; op: "+" | "-" | "*" | "/"; a: Node; b: Node };

export type FieldDef = { id: string; name: string; type: string; options?: string[]; expr?: string };

export const MAX_EXPR = 500;
const MAX_DEPTH = 40;

const keyOf = (name: string) => name.trim().toLowerCase();

/** Parses an expression. Returns the tree and the field names it refers to, or an error to show. */
export function parseFormula(src: unknown): { ast: Node; refs: string[] } | { error: string } {
  if (typeof src !== "string" || !src.trim()) return { error: "Write a formula, such as {Hours} * {Rate}." };
  if (src.length > MAX_EXPR) return { error: `Keep the formula under ${MAX_EXPR} characters.` };
  let i = 0;
  const refs: string[] = [];
  const s = src;
  const ws = () => { while (i < s.length && /\s/.test(s[i])) i++; };
  const fail = (msg: string): never => { throw new FormulaError(msg); };
  const expr = (depth: number): Node => {
    if (depth > MAX_DEPTH) fail("That formula has too many brackets.");
    let a = term(depth);
    for (;;) {
      ws();
      const c = s[i];
      if (c === "+" || c === "-" || c === "−") { i++; a = { k: "op", op: c === "+" ? "+" : "-", a, b: term(depth) }; }
      else return a;
    }
  };
  const term = (depth: number): Node => {
    let a = factor(depth);
    for (;;) {
      ws();
      const c = s[i];
      if (c === "*" || c === "×") { i++; a = { k: "op", op: "*", a, b: factor(depth) }; }
      else if (c === "/" || c === "÷") { i++; a = { k: "op", op: "/", a, b: factor(depth) }; }
      else return a;
    }
  };
  const factor = (depth: number): Node => {
    ws();
    const c = s[i];
    if (c === undefined) return fail("The formula ends too early.");
    if (c === "-" || c === "−") { i++; return { k: "neg", a: factor(depth + 1) }; }
    if (c === "+") { i++; return factor(depth + 1); }
    if (c === "(") {
      i++;
      const inner = expr(depth + 1);
      ws();
      if (s[i] !== ")") fail("A bracket isn’t closed.");
      i++;
      return inner;
    }
    if (c === "{") {
      const end = s.indexOf("}", i + 1);
      if (end < 0) fail("A field name is missing its closing }.");
      const name = s.slice(i + 1, end).trim();
      if (!name) fail("Put a field name between { and }.");
      i = end + 1;
      if (!refs.some((r) => keyOf(r) === keyOf(name))) refs.push(name);
      return { k: "ref", name };
    }
    const m = /^(\d+(?:\.\d*)?|\.\d+)/.exec(s.slice(i));
    if (m) { i += m[0].length; return { k: "num", v: Number(m[0]) }; }
    return fail(`“${c}” can’t be used here. Use numbers, {Field name}, + − × ÷ and brackets.`);
  };
  try {
    const ast = expr(0);
    ws();
    if (i < s.length) fail(s[i] === ")" ? "There’s a closing bracket without an opening one." : `“${s[i]}” can’t be used here. Use numbers, {Field name}, + − × ÷ and brackets.`);
    return { ast, refs };
  } catch (e) {
    if (e instanceof FormulaError) return { error: e.message };
    throw e;
  }
}

class FormulaError extends Error {}

/** Works a tree out. `lookup` gives a field's number by name, or null when it's empty or unknown. */
export function evalFormula(ast: Node, lookup: (name: string) => number | null): number | null {
  const go = (n: Node): number | null => {
    switch (n.k) {
      case "num": return n.v;
      case "ref": return lookup(n.name);
      case "neg": { const a = go(n.a); return a === null ? null : -a; }
      case "op": {
        const a = go(n.a); if (a === null) return null;
        const b = go(n.b); if (b === null) return null;
        if (n.op === "/" && b === 0) return null;
        const r = n.op === "+" ? a + b : n.op === "-" ? a - b : n.op === "*" ? a * b : a / b;
        return Number.isFinite(r) ? r : null;
      }
    }
  };
  const r = go(ast);
  // Tame float noise (0.1 + 0.2) without hiding real precision.
  return r === null ? null : Math.round(r * 1e9) / 1e9;
}

const numberish = (t: string) => t === "number" || t === "formula";

/**
 * Why a formula field can't be saved among these fields (null if it can): a syntax problem, a
 * reference to a field that doesn't exist or isn't a number, itself, or a loop through other formulas.
 */
export function formulaProblem(field: FieldDef, fields: FieldDef[]): string | null {
  const parsed = parseFormula(field.expr);
  if ("error" in parsed) return parsed.error;
  const byName = new Map(fields.map((f) => [keyOf(f.name), f]));
  for (const r of parsed.refs) {
    const f = byName.get(keyOf(r));
    if (!f) return `There’s no field called ${r} on this board.`;
    if (f.id === field.id) return "A formula can’t use itself.";
    if (!numberish(f.type)) return `${f.name} isn’t a number field, so a formula can’t use it.`;
  }
  // Follow formulas through other formulas; coming back to this one is a loop.
  const all = fields.some((f) => f.id === field.id) ? fields.map((f) => (f.id === field.id ? field : f)) : fields.concat([field]);
  const names = new Map(all.map((f) => [keyOf(f.name), f]));
  const seen = new Set<string>();
  const walk = (f: FieldDef, trail: string[]): string | null => {
    const p = parseFormula(f.expr);
    if ("error" in p) return null;
    for (const r of p.refs) {
      const g = names.get(keyOf(r));
      if (!g || g.type !== "formula") continue;
      if (g.id === field.id) return `These formulas use each other in a loop: ${trail.concat([g.name]).join(" → ")}.`;
      if (seen.has(g.id)) continue;
      seen.add(g.id);
      const found = walk(g, trail.concat([g.name]));
      if (found) return found;
    }
    return null;
  };
  return walk(field, [field.name]);
}

/** A number from a stored custom value: numbers, or numeric strings from older imports. */
export function numberOf(x: unknown): number | null {
  if (typeof x === "number") return Number.isFinite(x) ? x : null;
  if (typeof x === "string" && x.trim() !== "" && Number.isFinite(Number(x))) return Number(x);
  return null;
}

/**
 * Every formula field's value for one task, keyed by field id. Formulas may use other formulas;
 * a loop (which validation refuses) gives empty values rather than recursing forever.
 */
export function computeFormulas(custom: Record<string, unknown> | null | undefined, fields: FieldDef[]): Record<string, number | null> {
  const out: Record<string, number | null> = {};
  const formulas = fields.filter((f) => f.type === "formula");
  if (!formulas.length) return out;
  const byName = new Map(fields.map((f) => [keyOf(f.name), f]));
  const parsed = new Map(formulas.map((f) => [f.id, parseFormula(f.expr)]));
  const busy = new Set<string>();
  const valueOf = (f: FieldDef): number | null => {
    if (f.type !== "formula") return f.type === "number" ? numberOf((custom || {})[f.id]) : null;
    if (f.id in out) return out[f.id];
    if (busy.has(f.id)) return null;
    busy.add(f.id);
    const p = parsed.get(f.id);
    const v = !p || "error" in p ? null : evalFormula(p.ast, (name) => { const g = byName.get(keyOf(name)); return g ? valueOf(g) : null; });
    busy.delete(f.id);
    out[f.id] = v;
    return v;
  };
  for (const f of formulas) valueOf(f);
  return out;
}

/** One number-like field's value for a task: stored for number fields, worked out for formulas. */
export function fieldNumber(custom: Record<string, unknown> | null | undefined, field: FieldDef, fields: FieldDef[], formulas?: Record<string, number | null>): number | null {
  if (field.type === "number") return numberOf((custom || {})[field.id]);
  if (field.type === "formula") return (formulas || computeFormulas(custom, fields))[field.id] ?? null;
  return null;
}
