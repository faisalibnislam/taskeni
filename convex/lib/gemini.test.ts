import { describe, expect, test } from "vitest";
import { clampToSchema, toApiSchema, type GSchema } from "./gemini";

const schema: GSchema = {
  type: "OBJECT",
  properties: {
    steps: { type: "ARRAY", minItems: 1, maxItems: 2, description: "Steps.", items: { type: "STRING" } },
    nested: { type: "OBJECT", properties: { tags: { type: "ARRAY", maxItems: 1, items: { type: "STRING" } } } },
  },
};

describe("Gemini schema", () => {
  test("array limits move into the description, never into the request", () => {
    const api = toApiSchema(schema);
    const text = JSON.stringify(api);
    expect(text).not.toContain("maxItems");
    expect(text).not.toContain("minItems");
    expect((api as { properties: Record<string, { description?: string }> }).properties.steps.description).toBe("Steps. List at least 1 and at most 2 items.");
  });

  test("answers are trimmed to the limits", () => {
    expect(clampToSchema(schema, { steps: ["a", "b", "c"], nested: { tags: ["x", "y"] }, extra: 1 })).toEqual({ steps: ["a", "b"], nested: { tags: ["x"] }, extra: 1 });
  });
});
