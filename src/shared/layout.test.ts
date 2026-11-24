import { describe, expect, it } from "vitest";
import { COMPACT_MAX, EXPANDED_MIN, currentSegments, foldFrom, sizeClass } from "./layout";

describe("sizeClass", () => {
  it("splits at 600 and 1024", () => {
    expect(sizeClass(375)).toBe("compact");
    expect(sizeClass(COMPACT_MAX - 1)).toBe("compact");
    expect(sizeClass(COMPACT_MAX)).toBe("medium");
    expect(sizeClass(900)).toBe("medium");
    expect(sizeClass(EXPANDED_MIN - 1)).toBe("medium");
    expect(sizeClass(EXPANDED_MIN)).toBe("expanded");
    expect(sizeClass(1440)).toBe("expanded");
  });
});

describe("foldFrom", () => {
  const left = { x: 0, y: 0, width: 440, height: 1100 };
  const right = { x: 460, y: 0, width: 440, height: 1100 };

  it("finds a side-by-side fold and its hinge, in either order", () => {
    expect(foldFrom([left, right])).toEqual({ left, right, hingeX: 440, hingeWidth: 20 });
    expect(foldFrom([right, left])).toEqual({ left, right, hingeX: 440, hingeWidth: 20 });
    expect(foldFrom([left, { ...right, x: 440 }])!.hingeWidth).toBe(0);
  });

  it("ignores one segment, stacked segments, overlaps and junk", () => {
    expect(foldFrom(null)).toBeNull();
    expect(foldFrom([left])).toBeNull();
    expect(foldFrom([{ x: 0, y: 0, width: 900, height: 540 }, { x: 0, y: 560, width: 900, height: 540 }])).toBeNull();
    expect(foldFrom([left, { ...right, x: 300 }])).toBeNull();
    expect(foldFrom([left, { ...right, width: Number.NaN }])).toBeNull();
    expect(foldFrom([left, right, right])).toBeNull();
  });
});

describe("currentSegments", () => {
  it("prefers what the shell reported, then the Viewport Segments API", () => {
    const shell = [{ x: 0, y: 0, width: 400, height: 800 }, { x: 420, y: 0, width: 400, height: 800 }];
    expect(currentSegments({ __tkSegments: shell, viewport: { segments: [] } })).toBe(shell);
    expect(currentSegments({ viewport: { segments: shell } })).toEqual(shell);
    expect(currentSegments({ viewport: { segments: [shell[0]] } })).toBeNull();
    expect(currentSegments({})).toBeNull();
  });
});
