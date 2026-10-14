import { describe, expect, test } from "vitest";
import { mapLabelsByName, taskBrief, type BriefStore } from "./brief";

const S: BriefStore = {
  users: { u1: { id: "u1", name: "Priya Shah" }, u2: { id: "u2", name: "Jonas Berg" } },
  boards: {
    b1: { id: "b1", name: "Product", labels: [{ id: "l1", name: "Bug" }, { id: "l2", name: "Frontend" }], fields: [{ id: "f1", name: "Points", type: "number" }, { id: "f2", name: "Blocked on design", type: "checkbox" }] },
    b2: { id: "b2", name: "Support", labels: [{ id: "x1", name: "bug" }] },
  },
  lists: { li1: { id: "li1", name: "In progress" } },
  tasks: {
    t1: {
      id: "t1", key: "TSK-12", title: "Fix reset redirect", description: "Reset link lands on sign-in.", boardId: "b1", listId: "li1",
      assigneeIds: ["u1"], priority: "high", labelIds: ["l1", "l2"], dueDate: "2026-10-20", dueTime: "15:00", done: false,
      checklists: [{ title: "Steps", items: [{ text: "Reproduce", done: true }, { text: "Patch", done: false }] }],
      attachments: [{ name: "screen.png" }], custom: { f1: 3, f2: false },
      comments: [{ authorId: "u2", body: "Seen on Safari only", createdAt: Date.UTC(2026, 9, 13) }],
      blockedBy: ["t3"], prs: [{ repo: "acme/web", number: 7, state: "open", url: "https://github.com/acme/web/pull/7" }],
    },
    t2: { id: "t2", key: "TSK-13", title: "Write test", boardId: "b1", listId: "li1", parentId: "t1", done: true },
    t3: { id: "t3", key: "TSK-9", title: "Session refactor", boardId: "b1", listId: "li1", done: false },
  },
};

describe("copy for AI brief", () => {
  test("covers the task's visible fields in Markdown", () => {
    const md = taskBrief(S, "t1", { url: "https://app.taskeni.app/b/b1/t/t1" });
    expect(md).toMatchInlineSnapshot(`
      "# TSK-12: Fix reset redirect

      - Board: Product → In progress
      - Status: Open
      - Priority: High
      - Assignees: Priya Shah
      - Labels: Bug, Frontend
      - Due: 2026-10-20 15:00
      - Link: https://app.taskeni.app/b/b1/t/t1

      ## Fields
      - Points: 3
      - Blocked on design: No

      ## Description
      Reset link lands on sign-in.

      ## Steps
      - [x] Reproduce
      - [ ] Patch

      ## Subtasks
      - [x] TSK-13 Write test

      ## Related
      - Blocked by: TSK-9 Session refactor
      - Pull request: acme/web#7 (open) https://github.com/acme/web/pull/7

      ## Files
      - screen.png

      ## Recent comments
      **Jonas Berg** (2026-10-13):
      Seen on Safari only
      "
    `);
  });

  test("leaves out internal ids and unknown tasks", () => {
    const md = taskBrief(S, "t1");
    expect(md).not.toMatch(/\bu1\b|\bl1\b|\bli1\b|storage/);
    expect(taskBrief(S, "nope")).toBe("");
  });

  test("labels follow by name, case-insensitively; unmatched ones are reported", () => {
    expect(mapLabelsByName(S.boards.b1, S.boards.b2, ["l1", "l2"])).toEqual({ ids: ["x1"], dropped: ["Frontend"] });
  });
});
