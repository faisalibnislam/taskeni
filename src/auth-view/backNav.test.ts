import { describe, expect, it } from "vitest";
import { shouldStepBack } from "./backNav";

describe("shouldStepBack", () => {
  const now = 1_800_000_000_000;
  it("steps back only for someone who arrived signed in, by Back or Forward", () => {
    expect(shouldStepBack(true, now, now - 300, "navigate")).toBe(true); // client-side Back just now
    expect(shouldStepBack(true, now, 0, "back_forward")).toBe(true); // a Back page load
    expect(shouldStepBack(true, now, now - 5000, "navigate")).toBe(false); // opened by a link
    expect(shouldStepBack(false, now, now - 300, "back_forward")).toBe(false); // signed in on this page
  });
});
