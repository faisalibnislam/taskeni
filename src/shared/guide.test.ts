import { describe, expect, test } from "vitest";
import { cleanGuide, GUIDE_MAX, guideForAI, guideHash, guideLegend, shouldShowGuide } from "./guide";

describe("board guide", () => {
  test("cleanGuide bounds and trims", () => {
    expect(cleanGuide("# Hi \n\n")).toBe("# Hi");
    expect(cleanGuide(42)).toBe("");
    expect(cleanGuide("x".repeat(GUIDE_MAX + 50))).toHaveLength(GUIDE_MAX);
  });
  test("guideHash changes with the text, ignores surrounding space, is empty for no guide", () => {
    expect(guideHash("")).toBe("");
    expect(guideHash("  ")).toBe("");
    expect(guideHash("Hello")).toBe(guideHash("  Hello\n"));
    expect(guideHash("Hello")).not.toBe(guideHash("Hello!"));
  });
  test("shouldShowGuide: once per version", () => {
    expect(shouldShowGuide("", {}, "b")).toBe(false);
    expect(shouldShowGuide("Rules", {}, "b")).toBe(true);
    expect(shouldShowGuide("Rules", { b: guideHash("Rules") }, "b")).toBe(false);
    expect(shouldShowGuide("New rules", { b: guideHash("Rules") }, "b")).toBe(true);
    expect(shouldShowGuide("Rules", null, "b")).toBe(true);
  });
  test("guideForAI keeps short guides and cuts long ones at a line", () => {
    expect(guideForAI(" Short ")).toBe("Short");
    const long = Array.from({ length: 100 }, (_, i) => "Line " + i + " of the guide").join("\n");
    const cut = guideForAI(long, 200);
    expect(cut.length).toBeLessThan(240);
    expect(cut).toMatch(/guide\n… \(the guide continues\)$/);
  });
  test("guideLegend lists columns in order with their limits, and named labels", () => {
    const board = { listOrder: ["l2", "l1", "gone", "l3"], completionListId: "l3", labels: [{ id: "a", name: "Bug", tone: "red" }, { id: "b", name: " ", tone: "gray" }] };
    const lists = { l1: { id: "l1", name: "Doing", wipLimit: 3, staleDays: 1 }, l2: { id: "l2", name: "To do" }, l3: { id: "l3", name: "Done", staleDays: 5 }, l4: { id: "l4", name: "Old", archived: true } };
    expect(guideLegend(board, lists)).toEqual({
      columns: [
        { id: "l2", name: "To do", notes: [] },
        { id: "l1", name: "Doing", notes: ["limit 3 tasks", "flags tasks idle for more than 1 day"] },
        { id: "l3", name: "Done", notes: ["tasks moved here are done", "flags tasks idle for more than 5 days"] },
      ],
      labels: [{ id: "a", name: "Bug", tone: "red" }],
    });
  });
});
