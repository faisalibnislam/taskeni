import { describe, expect, test } from "vitest";
import { computeFormulas, evalFormula, fieldNumber, formulaProblem, numberOf, parseFormula, type FieldDef } from "./formula";

const run = (src: string, vals: Record<string, number | null> = {}) => {
  const p = parseFormula(src);
  if ("error" in p) throw new Error(p.error);
  return evalFormula(p.ast, (n) => (n.toLowerCase() in vals ? vals[n.toLowerCase()] : null));
};

describe("parseFormula / evalFormula", () => {
  test("precedence and brackets", () => {
    expect(run("1 + 2 * 3")).toBe(7);
    expect(run("(1 + 2) * 3")).toBe(9);
    expect(run("10 - 4 - 3")).toBe(3);
    expect(run("12 / 3 / 2")).toBe(2);
    expect(run("2 × 3 ÷ 4")).toBe(1.5);
    expect(run("-2 * -(3 + 1)")).toBe(8);
    expect(run("8 − 3")).toBe(5);
    expect(run(".5 + 1.")).toBe(1.5);
    expect(run("0.1 + 0.2")).toBe(0.3);
  });
  test("field references, case-insensitive, with spaces", () => {
    expect(run("{Hours} * {Rate}", { hours: 3, rate: 50 })).toBe(150);
    expect(run("{ hours }*2", { hours: 4 })).toBe(8);
    const p = parseFormula("{A} + {a} + {B}");
    expect("refs" in p && p.refs).toEqual(["A", "B"]);
  });
  test("division by zero and missing values give empty", () => {
    expect(run("1 / 0")).toBeNull();
    expect(run("{X} / ({Y} - 2)", { x: 4, y: 2 })).toBeNull();
    expect(run("{Missing} + 1")).toBeNull();
    expect(run("{Hours} * 2", { hours: null })).toBeNull();
  });
  test("syntax errors are explained, never evaluated", () => {
    for (const bad of ["", "1 +", "(1 + 2", "1 + 2)", "{Hours", "{}", "alert(1)", "1 ** 2", "2 ^ 3", "a.b", "1 2"]) {
      expect("error" in parseFormula(bad)).toBe(true);
    }
    expect("error" in parseFormula("1+".repeat(300) + "1")).toBe(true); // too long
    expect("error" in parseFormula("(".repeat(60) + "1" + ")".repeat(60))).toBe(true); // too deep
    expect("error" in parseFormula(42)).toBe(true);
  });
});

const F = (id: string, name: string, type: string, expr?: string): FieldDef => ({ id, name, type, options: [], expr });

describe("formulaProblem", () => {
  const base = [F("h", "Hours", "number"), F("r", "Rate", "number"), F("s", "Stage", "select")];
  test("a good formula passes", () => {
    expect(formulaProblem(F("c", "Cost", "formula", "{Hours} * {Rate}"), base)).toBeNull();
  });
  test("unknown, non-number and self references are refused", () => {
    expect(formulaProblem(F("c", "Cost", "formula", "{Hourz} * 2"), base)).toMatch(/no field called Hourz/);
    expect(formulaProblem(F("c", "Cost", "formula", "{Stage} * 2"), base)).toMatch(/isn’t a number field/);
    expect(formulaProblem(F("c", "Cost", "formula", "{Cost} + 1"), base.concat([F("c", "Cost", "formula", "1")]))).toMatch(/itself/);
  });
  test("loops between formulas are refused", () => {
    const fields = base.concat([F("a", "A", "formula", "{B} + 1"), F("b", "B", "formula", "{C} * 2"), F("c", "C", "formula", "{Hours}")]);
    expect(formulaProblem(fields[3], fields)).toBeNull();
    const loop = F("c", "C", "formula", "{A} + {Hours}");
    expect(formulaProblem(loop, fields)).toMatch(/loop: C → A → B → C/);
  });
  test("formulas may use other formulas", () => {
    const fields = base.concat([F("c", "Cost", "formula", "{Hours} * {Rate}")]);
    expect(formulaProblem(F("t", "With tax", "formula", "{Cost} * 1.2"), fields)).toBeNull();
  });
});

describe("computeFormulas / fieldNumber", () => {
  const fields = [F("h", "Hours", "number"), F("r", "Rate", "number"), F("c", "Cost", "formula", "{Hours} * {Rate}"), F("t", "With tax", "formula", "{Cost} * 1.2")];
  test("chains formulas", () => {
    expect(computeFormulas({ h: 2, r: 50 }, fields)).toEqual({ c: 100, t: 120 });
    expect(computeFormulas({ h: 2 }, fields)).toEqual({ c: null, t: null });
    expect(fieldNumber({ h: "3", r: 10 }, fields[2], fields)).toBe(30);
    expect(fieldNumber({ h: 3 }, fields[0], fields)).toBe(3);
  });
  test("a stored loop gives empty values instead of hanging", () => {
    const loop = [F("a", "A", "formula", "{B} + 1"), F("b", "B", "formula", "{A} + 1")];
    expect(computeFormulas({}, loop)).toEqual({ a: null, b: null });
  });
  test("numberOf", () => {
    expect(numberOf(3)).toBe(3);
    expect(numberOf("2.5")).toBe(2.5);
    expect(numberOf("")).toBeNull();
    expect(numberOf("abc")).toBeNull();
    expect(numberOf(Infinity)).toBeNull();
  });
});
