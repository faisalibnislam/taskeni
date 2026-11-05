import { describe, expect, test } from "vitest";
import { aggregate, cleanFields, cleanListTotals, fmtMinutes, fmtNumber, fmtSource, numberSources, rollup } from "./numbers";

const fields = [
  { id: "pts", name: "Points", type: "number", options: [] },
  { id: "rate", name: "Rate", type: "number", options: [] },
  { id: "cost", name: "Cost", type: "formula", options: [], expr: "{Points} * {Rate}" },
  { id: "stage", name: "Stage", type: "select", options: ["A"] },
];
const tasks = [
  { estimate: 60, timeLogs: [{ minutes: 30 }, { minutes: 15 }], custom: { pts: 3, rate: 10 } },
  { estimate: null, timeLogs: [], custom: { pts: 5 } },
  { estimate: 120, custom: {} },
];

describe("totals", () => {
  test("sources list number and formula fields only", () => {
    expect(numberSources(fields).map((s) => s.value)).toEqual(["estimate", "logged", "field:pts", "field:rate", "field:cost"]);
  });
  test("sum and average skip tasks without a value", () => {
    expect(aggregate(tasks, "estimate", "sum", fields)).toEqual({ value: 180, count: 2 });
    expect(aggregate(tasks, "estimate", "avg", fields)).toEqual({ value: 90, count: 2 });
    expect(aggregate(tasks, "logged", "sum", fields)).toEqual({ value: 45, count: 1 });
    expect(aggregate(tasks, "field:pts", "avg", fields)).toEqual({ value: 4, count: 2 });
    expect(aggregate(tasks, "field:cost", "sum", fields)).toEqual({ value: 30, count: 1 });
    expect(aggregate([], "field:pts", "avg", fields)).toEqual({ value: null, count: 0 });
    expect(aggregate(tasks, "field:gone", "sum", fields)).toEqual({ value: 0, count: 0 });
  });
  test("formatting", () => {
    expect(fmtMinutes(0)).toBe("0m");
    expect(fmtMinutes(45)).toBe("45m");
    expect(fmtMinutes(90)).toBe("1h 30m");
    expect(fmtMinutes(120)).toBe("2h");
    expect(fmtMinutes(62.6)).toBe("1h 3m");
    expect(fmtMinutes(60 * 1200)).toBe("1,200h");
    expect(fmtNumber(1234.567)).toBe("1,234.57");
    expect(fmtNumber(null)).toBe("");
    expect(fmtSource(90, "logged")).toBe("1h 30m");
    expect(fmtSource(2.5, "field:pts")).toBe("2.5");
    expect(fmtSource(null, "field:pts")).toBe("—");
  });
  test("cleanListTotals whitelists the setting", () => {
    expect(cleanListTotals(null)).toBeNull();
    expect(cleanListTotals({ source: "estimate", op: "sum" })).toEqual({ source: "estimate", op: "sum" });
    expect(cleanListTotals({ source: "field:cf_1", op: "avg", extra: 1 })).toEqual({ source: "field:cf_1", op: "avg" });
    expect(cleanListTotals({ source: "title", op: "sum" })).toHaveProperty("error");
    expect(cleanListTotals({ source: "logged", op: "max" })).toHaveProperty("error");
    expect(cleanListTotals("estimate")).toHaveProperty("error");
  });
});

describe("rollup", () => {
  test("adds up subtasks' estimates, logged time and number fields", () => {
    const r = rollup(tasks, fields);
    expect(r.estimate).toBe(180);
    expect(r.logged).toBe(45);
    expect(r.fields).toEqual({ pts: 8, rate: 10, cost: 30 });
    expect(r.counted).toEqual({ pts: 2, rate: 1, cost: 1 });
    expect(rollup([], fields)).toEqual({ estimate: 0, logged: 0, fields: {}, counted: {} });
  });
});

describe("cleanFields", () => {
  test("keeps known shapes, bounds the rest", () => {
    const { fields: out, problem } = cleanFields([
      { id: "a", name: " Hours ", type: "number", options: [], junk: 1 },
      { id: "a", name: "Dupe", type: "number" },
      { id: "b", name: "Old", type: "rating" },
      null,
      { name: "No id", type: "text" },
      { id: "c", name: "Cost", type: "formula", expr: "{Hours} * 2" },
    ]);
    expect(problem).toBeNull();
    expect(out).toEqual([
      { id: "a", name: "Hours", type: "number", options: [] },
      { id: "b", name: "Old", type: "text", options: [] },
      { id: "c", name: "Cost", type: "formula", options: [], expr: "{Hours} * 2" },
    ]);
    expect(cleanFields("nope")).toEqual({ fields: [], problem: null });
  });
  test("refuses a new or changed formula that doesn't work", () => {
    expect(cleanFields([{ id: "c", name: "Cost", type: "formula", expr: "{Nope} * 2" }]).problem).toMatch(/^Cost: There’s no field called Nope/);
    expect(cleanFields([{ id: "a", name: "A", type: "formula", expr: "{B}" }, { id: "b", name: "B", type: "formula", expr: "{A}" }]).problem).toMatch(/loop/);
  });
  test("an unchanged formula that lost its field still saves", () => {
    const before = [{ id: "h", name: "Hours", type: "number" }, { id: "c", name: "Cost", type: "formula", expr: "{Hours} * 2" }];
    expect(cleanFields([before[1]], before).problem).toBeNull();
  });
});
