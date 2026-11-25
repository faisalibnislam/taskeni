// @vitest-environment edge-runtime
/// <reference types="vite/client" />
/*
 * What the web app's live subscriptions send for one team (25 people with profile pictures, 1,000
 * tasks, 4,000 comments, 6,000 history rows), and so what each everyday write costs when it makes
 * them re-run. Opt-in, since it's a measurement, not a check:
 *   PERF=1 npx vitest run convex/perf.test.ts
 *
 * Which subscriptions a write re-runs follows from what each query reads (Convex re-runs a query
 * when a document or index range it read changes); the "write isolation" tests in
 * platform.test.ts pin the documents that must stay unchanged.
 */
import { convexTest } from "convex-test";
import { describe, expect, test } from "vitest";
import rateLimiterTest from "@convex-dev/rate-limiter/test";
import mcpTest from "@convex-dev/mcp/test";
import presenceTest from "@convex-dev/presence/test";
import { api } from "./_generated/api";
import schema from "./schema";

const modules = import.meta.glob("./**/*.ts");
const PEOPLE = 25;
const TASKS = 1000;

const kb = (x: unknown) => new TextEncoder().encode(JSON.stringify(x)).length / 1024;

describe.skipIf(!process.env.PERF)("subscription payloads", () => {
  test("one team", { timeout: 300_000 }, async () => {
    const t = convexTest(schema, modules);
    rateLimiterTest.register(t);
    mcpTest.register(t);
    presenceTest.register(t);
    // A 192px JPEG data URL is 10–20 KB; 14 KB of base64 stands in for one.
    const avatar = "data:image/jpeg;base64," + "A".repeat(14_000);
    const { owner } = await t.run(async (ctx) => {
      const ids = [];
      for (let i = 0; i < PEOPLE; i++) ids.push(await ctx.db.insert("users", { name: "Person " + i, email: `p${i}@taskeni.test`, avatar, title: "Designer", color: "blue" }));
      const sessionId = await ctx.db.insert("authSessions", { userId: ids[0], expirationTime: Date.now() + 86400e3 });
      await ctx.db.insert("workspaces", { cid: "ws", name: "Team", ownerId: ids[0], taskSeq: 0, plan: "business" });
      for (let i = 0; i < PEOPLE; i++) await ctx.db.insert("members", { wsId: "ws", userId: ids[i], role: i ? "member" : "owner", joinedAt: 1 });
      const lists = ["l0", "l1", "l2", "l3"];
      for (let b = 0; b < 8; b++) {
        await ctx.db.insert("boards", { cid: "b" + b, wsId: "ws", name: "Board " + b, visibility: "workspace", memberIds: [], labels: [], listOrder: lists.map((l) => "b" + b + l), creatorId: ids[0], createdAt: 1 } as never);
        for (const l of lists) await ctx.db.insert("lists", { cid: "b" + b + l, wsId: "ws", boardId: "b" + b, name: l } as never);
      }
      const now = Date.now();
      for (let i = 0; i < TASKS; i++) {
        const b = "b" + (i % 8);
        await ctx.db.insert("tasks", {
          cid: "t" + i, wsId: "ws", boardId: b, listId: b + "l" + (i % 4), order: i, key: "TSK-" + i, title: "Task number " + i + " with a reasonably long title",
          description: "Some description text. ".repeat(4), assigneeIds: [ids[i % PEOPLE]], priority: "none", labelIds: [], dueDate: null, done: false, completedAt: null,
          checklists: [], attachments: [], followers: [ids[i % PEOPLE]], archived: false, createdAt: now, createdBy: ids[0], updatedAt: now, settledAt: Number.MAX_SAFE_INTEGER,
        } as never);
        for (let c = 0; c < 4; c++) await ctx.db.insert("comments", { cid: `c${i}_${c}`, wsId: "ws", boardId: b, taskId: "t" + i, authorId: ids[c], body: "A comment on this task, a sentence or so long.", createdAt: now } as never);
        for (let a = 0; a < 6; a++) await ctx.db.insert("activity", { cid: `a${i}_${a}`, wsId: "ws", boardId: b, taskId: "t" + i, userId: ids[a], text: "moved this task to Doing", at: now - a } as never);
      }
      return { owner: { userId: ids[0], sessionId } };
    });
    const as = t.withIdentity({ subject: `${owner.userId}|${owner.sessionId}` });
    const cutoff = Date.now() - 60 * 86400e3;
    const sizes: Record<string, number> = {
      bootstrap: kb(await as.query(api.app.bootstrap, {})),
      myPrefs: kb(await as.query(api.app.myPrefs, {})),
      workspaceCore: kb(await as.query(api.app.workspaceCore, { wsId: "ws" })),
      workspaceTasks: kb(await as.query(api.app.workspaceTasks, { wsId: "ws", cutoff })),
      workspaceComments: kb(await as.query(api.app.workspaceComments, { wsId: "ws" })),
      workspaceActivity: kb(await as.query(api.app.workspaceActivity, { wsId: "ws", since: cutoff })),
      workspaceVotes: kb(await as.query(api.app.workspaceVotes, { wsId: "ws" })),
      workspacePlacements: kb(await as.query(api.app.workspacePlacements, { wsId: "ws" })),
      coldCounts: kb(await as.query(api.app.coldCounts, { wsId: "ws", cutoff })),
      myNotifications: kb(await as.query(api.app.myNotifications, {})),
    };
    expect(sizes.bootstrap).toBeGreaterThan(0);
    // Every query that checks the signed-in person reads their user document (lib/viewer.ts), so
    // before preferences moved out, a preference write re-ran all of them; bootstrap also reads
    // every teammate's user document, so it re-ran for everyone.
    const viewerQueries = Object.keys(sizes).filter((k) => k !== "myPrefs");
    const perViewer = viewerQueries.reduce((s, k) => s + sizes[k], 0);
    const rows = Object.entries(sizes).map(([k, v]) => `${k.padEnd(22)}${v.toFixed(1).padStart(9)} KB`);
    rows.push("");
    rows.push(`open a task (records "seen" in prefs), before: ${(perViewer + (PEOPLE - 1) * sizes.bootstrap).toFixed(0)} KB re-sent (all ${viewerQueries.length} of my subscriptions + bootstrap of ${PEOPLE - 1} teammates)`);
    rows.push(`open a task, after: ${sizes.myPrefs.toFixed(1)} KB (myPrefs only)`);
    rows.push(`create a task, before: bootstrap x ${PEOPLE} members = ${(PEOPLE * sizes.bootstrap).toFixed(0)} KB on top of the task subscriptions`);
    rows.push(`create a task, after: 0 KB of bootstrap`);
    process.stdout.write("\n" + rows.join("\n") + "\n");
  });
});
