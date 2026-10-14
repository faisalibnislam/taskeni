import { describe, expect, test } from "vitest";
import { parseQuickAdd, type QuickAddContext, type QuickAddResult } from "./quickAdd";

// 2026-10-14 is a Wednesday.
const ctx: QuickAddContext = {
  today: "2026-10-14",
  members: [
    { id: "u_priya", name: "Priya Shah", email: "priya@airly.studio" },
    { id: "u_lena", name: "Lena Park", email: "lena.park@airly.studio" },
    { id: "u_marcus", name: "Marcus Lee", email: "mlee@airly.studio" },
    { id: "u_sam", name: "Sam Ortiz" },
    { id: "u_samantha", name: "Samantha Cole" },
  ],
  labels: [
    { id: "l_email", name: "Email" },
    { id: "l_bug", name: "Bug" },
    { id: "l_follow", name: "Follow up" },
    { id: "l_design", name: "Design" },
  ],
};

type Case = [input: string, expected: Partial<Omit<QuickAddResult, "tokens">>];

const run = (input: string) => {
  const result: Partial<QuickAddResult> = parseQuickAdd(input, ctx);
  delete result.tokens;
  return result;
};

describe("dates", () => {
  test.each<Case>([
    ["Pay invoice today", { title: "Pay invoice", dueDate: "2026-10-14", dueTime: null }],
    ["Pay invoice tomorrow", { title: "Pay invoice", dueDate: "2026-10-15" }],
    ["Pay invoice tmrw", { title: "Pay invoice", dueDate: "2026-10-15" }],
    ["Call vendor tonight", { title: "Call vendor", dueDate: "2026-10-14", dueTime: "18:00" }],
    ["Call vendor tonight at 9pm", { title: "Call vendor", dueDate: "2026-10-14", dueTime: "21:00" }],
    ["Review what shipped yesterday", { title: "Review what shipped yesterday", dueDate: null }],
    ["Ship it friday", { title: "Ship it", dueDate: "2026-10-16" }],
    ["Ship it fri", { title: "Ship it", dueDate: "2026-10-16" }],
    ["Standup wednesday", { title: "Standup", dueDate: "2026-10-21" }], // today excluded
    ["Standup mon", { title: "Standup", dueDate: "2026-10-19" }],
    ["Demo next friday", { title: "Demo", dueDate: "2026-10-23" }],
    ["Demo next monday", { title: "Demo", dueDate: "2026-10-19" }],
    ["Demo this friday", { title: "Demo", dueDate: "2026-10-16" }],
    ["Demo this wednesday", { title: "Demo", dueDate: "2026-10-14" }],
    ["Renew domain in 3 days", { title: "Renew domain", dueDate: "2026-10-17" }],
    ["Renew domain in 2 weeks", { title: "Renew domain", dueDate: "2026-10-28" }],
    ["Renew domain in a week", { title: "Renew domain", dueDate: "2026-10-21" }],
    ["Renew domain in 1 month", { title: "Renew domain", dueDate: "2026-11-14" }],
    ["Plan sprint next week", { title: "Plan sprint", dueDate: "2026-10-19" }],
    ["Close books next month", { title: "Close books", dueDate: "2026-11-01" }],
    ["Wrap up eow", { title: "Wrap up", dueDate: "2026-10-16" }],
    ["Wrap up end of week", { title: "Wrap up", dueDate: "2026-10-16" }],
    ["Invoice end of the month", { title: "Invoice", dueDate: "2026-10-31" }],
    ["Invoice eom", { title: "Invoice", dueDate: "2026-10-31" }],
    ["Launch oct 20", { title: "Launch", dueDate: "2026-10-20" }],
    ["Launch October 20th", { title: "Launch", dueDate: "2026-10-20" }],
    ["Launch 20 oct", { title: "Launch", dueDate: "2026-10-20" }],
    ["Launch 10/20", { title: "Launch", dueDate: "2026-10-20" }],
    ["Launch 2026-10-20", { title: "Launch", dueDate: "2026-10-20" }],
    ["Launch oct 1", { title: "Launch", dueDate: "2027-10-01" }], // past rolls to next year
    ["Launch 10/1", { title: "Launch", dueDate: "2027-10-01" }],
    ["Launch jan 5 2028", { title: "Launch", dueDate: "2028-01-05" }],
    ["Board review May 3", { title: "Board review", dueDate: "2027-05-03" }],
    ["Plan march 5", { title: "Plan", dueDate: "2027-03-05" }],
    ["Report due friday", { title: "Report", dueDate: "2026-10-16" }],
    ["Report due by friday", { title: "Report", dueDate: "2026-10-16" }],
    ["Send deck on oct 20", { title: "Send deck", dueDate: "2026-10-20" }],
    ["Buy milk tomorrow.", { title: "Buy milk.", dueDate: "2026-10-15" }],
  ])("%s", (input, expected) => {
    expect(run(input)).toMatchObject(expected);
  });
});

describe("dates: never guess", () => {
  test.each<Case>([
    ["Email Lena about May", { title: "Email Lena about May", dueDate: null }],
    ["Join the march", { title: "Join the march", dueDate: null }],
    ["Wear sun hat to the offsite", { title: "Wear sun hat to the offsite", dueDate: null }],
    ["Call mom sun", { title: "Call mom", dueDate: "2026-10-18" }], // last word
    ["Call mom on sun about trip", { title: "Call mom about trip", dueDate: "2026-10-18" }],
    ["Sat with design to review flows", { title: "Sat with design to review flows", dueDate: null }],
    ["Launch 2026-02-30", { title: "Launch 2026-02-30", dueDate: null }],
    ["Send report on time", { title: "Send report on time", dueDate: null, dueTime: null }],
    ["Next steps doc", { title: "Next steps doc", dueDate: null }],
    ["Meet at 9 with Lena", { title: "Meet at 9 with Lena", dueTime: null }],
  ])("%s", (input, expected) => {
    expect(run(input)).toMatchObject(expected);
  });
});

describe("times", () => {
  test.each<Case>([
    ["Sync at 3pm", { title: "Sync", dueTime: "15:00", dueDate: null }],
    ["Sync 3pm", { title: "Sync", dueTime: "15:00" }],
    ["Sync 3:30 pm", { title: "Sync", dueTime: "15:30" }],
    ["Sync at 9:05am", { title: "Sync", dueTime: "09:05" }],
    ["Sync 15:00", { title: "Sync", dueTime: "15:00" }],
    ["Lunch noon", { title: "Lunch", dueTime: "12:00" }],
    ["Deploy at midnight", { title: "Deploy", dueTime: "00:00", dueDate: null }],
    ["Deploy 12am", { title: "Deploy", dueTime: "00:00" }],
    ["Deploy 12pm", { title: "Deploy", dueTime: "12:00" }],
    ["Submit by 5pm", { title: "Submit", dueTime: "17:00" }],
    ["Sync tomorrow at 3pm", { title: "Sync", dueDate: "2026-10-15", dueTime: "15:00" }],
  ])("%s", (input, expected) => {
    expect(run(input)).toMatchObject(expected);
  });
});

describe("priority", () => {
  test.each<Case>([
    ["Fix login !urgent", { title: "Fix login", priority: "urgent" }],
    ["Fix login !high", { title: "Fix login", priority: "high" }],
    ["Fix login !med", { title: "Fix login", priority: "medium" }],
    ["Fix login !medium", { title: "Fix login", priority: "medium" }],
    ["Fix login !low", { title: "Fix login", priority: "low" }],
    ["Fix login !1", { title: "Fix login", priority: "urgent" }],
    ["Fix login !4", { title: "Fix login", priority: "low" }],
    ["Fix login p2", { title: "Fix login", priority: "high" }],
    ["P3 tidy backlog", { title: "tidy backlog", priority: "medium" }],
    ["Fix login !soon", { title: "Fix login !soon", priority: "none" }],
    ["Convert mp3 files", { title: "Convert mp3 files", priority: "none" }],
  ])("%s", (input, expected) => {
    expect(run(input)).toMatchObject(expected);
  });
});

describe("assignees", () => {
  test.each<Case>([
    ["Draft brief @lena", { title: "Draft brief", assigneeIds: ["u_lena"] }],
    ["Draft brief @LENA", { title: "Draft brief", assigneeIds: ["u_lena"] }],
    ["Draft brief @pri", { title: "Draft brief", assigneeIds: ["u_priya"] }],
    ["Draft brief @lenapark", { title: "Draft brief", assigneeIds: ["u_lena"] }],
    ["Draft brief @mlee", { title: "Draft brief", assigneeIds: ["u_marcus"] }],
    ["Draft brief @lena.park", { title: "Draft brief", assigneeIds: ["u_lena"] }],
    ["Draft brief @sam", { title: "Draft brief", assigneeIds: ["u_sam"] }], // exact beats prefix
    ["Draft brief @sa", { title: "Draft brief @sa", assigneeIds: [] }], // ambiguous prefix
    ["Draft brief @nobody", { title: "Draft brief @nobody", assigneeIds: [] }],
    ["Pair @lena @marcus, then ship", { title: "Pair, then ship", assigneeIds: ["u_lena", "u_marcus"] }],
    ["Email priya@airly.studio", { title: "Email priya@airly.studio", assigneeIds: [] }],
  ])("%s", (input, expected) => {
    expect(run(input)).toMatchObject(expected);
  });
});

describe("labels", () => {
  test.each<Case>([
    ["Triage crash #bug", { title: "Triage crash", labelIds: ["l_bug"] }],
    ["Triage crash #BUG #design", { title: "Triage crash", labelIds: ["l_bug", "l_design"] }],
    ['Ping client #"Follow up"', { title: "Ping client", labelIds: ["l_follow"] }],
    ["Ping client #follow-up", { title: "Ping client", labelIds: ["l_follow"] }],
    ["Ping client #follow_up today", { title: "Ping client", labelIds: ["l_follow"], dueDate: "2026-10-14" }],
    ["Fix #42 crash", { title: "Fix #42 crash", labelIds: [] }],
    ["Tweet #launchday", { title: "Tweet #launchday", labelIds: [] }],
    ['Ping #"Not a label" now', { title: 'Ping #"Not a label" now', labelIds: [] }],
  ])("%s", (input, expected) => {
    expect(run(input)).toMatchObject(expected);
  });
});

describe("repeat", () => {
  test.each<Case>([
    ["Water plants daily", { title: "Water plants", repeat: { freq: "daily" }, dueDate: "2026-10-14" }],
    ["Water plants every day", { title: "Water plants", repeat: { freq: "daily" }, dueDate: "2026-10-14" }],
    ["Check inbox every weekday", { title: "Check inbox", repeat: { freq: "weekdays" }, dueDate: "2026-10-14" }],
    ["Check inbox weekdays", { title: "Check inbox", repeat: { freq: "weekdays" } }],
    ["1:1 every monday", { title: "1:1", repeat: { freq: "weekly", weekdays: [1] }, dueDate: "2026-10-19" }],
    [
      "every mon and thu at 9am standup",
      { title: "standup", repeat: { freq: "weekly", weekdays: [1, 4] }, dueDate: "2026-10-15", dueTime: "09:00" },
    ],
    ["Gym every mon, wed, fri", { title: "Gym", repeat: { freq: "weekly", weekdays: [1, 3, 5] }, dueDate: "2026-10-14" }],
    ["Family call every sun", { title: "Family call", repeat: { freq: "weekly", weekdays: [0] }, dueDate: "2026-10-18" }],
    ["Retro weekly", { title: "Retro", repeat: { freq: "weekly", weekdays: [3] }, dueDate: "2026-10-14" }],
    ["Retro weekly on friday", { title: "Retro", repeat: { freq: "weekly", weekdays: [5] }, dueDate: "2026-10-16" }],
    ["Payroll monthly", { title: "Payroll", repeat: { freq: "monthly", monthDay: 14 }, dueDate: "2026-10-14" }],
    ["Payroll every month", { title: "Payroll", repeat: { freq: "monthly", monthDay: 14 } }],
    ["Rent every month on the 15th", { title: "Rent", repeat: { freq: "monthly", monthDay: 15 }, dueDate: "2026-10-15" }],
    ["Rent every month on the 1st", { title: "Rent", repeat: { freq: "monthly", monthDay: 1 }, dueDate: "2026-11-01" }],
    ["Close every month on the 31st", { title: "Close", repeat: { freq: "monthly", monthDay: 31 }, dueDate: "2026-10-31" }],
    ["Write report daily starting oct 20", { title: "Write report starting", repeat: { freq: "daily" }, dueDate: "2026-10-20" }],
    ["Do it every time", { title: "Do it every time", repeat: null }],
  ])("%s", (input, expected) => {
    expect(run(input)).toMatchObject(expected);
  });
});

describe("combined + title rules", () => {
  test("all four fields", () => {
    expect(run("Review launch email tomorrow @lena #email !high")).toEqual({
      title: "Review launch email",
      assigneeIds: ["u_lena"],
      labelIds: ["l_email"],
      priority: "high",
      dueDate: "2026-10-15",
      dueTime: null,
      repeat: null,
    });
  });

  test("first date wins; later ones stay in the title", () => {
    expect(run("Move sync from friday to monday")).toMatchObject({ title: "Move sync from to monday", dueDate: "2026-10-16" });
  });

  test("all-token input keeps the original as title", () => {
    expect(run("  tomorrow !high  ")).toMatchObject({ title: "tomorrow !high", dueDate: "2026-10-15", priority: "high" });
  });

  test("punctuation left at removal seams is tidied", () => {
    expect(run("Call Lena, at 3pm, re budget")).toMatchObject({ title: "Call Lena, re budget", dueTime: "15:00" });
    expect(run("Wait! check logs, tomorrow")).toMatchObject({ title: "Wait! check logs", dueDate: "2026-10-15" });
  });

  test("plain text passes through untouched apart from whitespace", () => {
    expect(run("  Write   the   spec ")).toMatchObject({ title: "Write the spec", dueDate: null, priority: "none" });
  });
});

describe("tokens", () => {
  test("report original character ranges, sorted by start", () => {
    const input = "Review launch email tomorrow @lena #email !high";
    const { tokens } = parseQuickAdd(input, ctx);
    expect(tokens.map((t) => [t.kind, input.slice(t.start, t.end), t.value])).toEqual([
      ["date", "tomorrow", "2026-10-15"],
      ["assignee", "@lena", "u_lena"],
      ["label", "#email", "l_email"],
      ["priority", "!high", "high"],
    ]);
    expect(tokens.map((t) => t.display)).toEqual(["Tomorrow", "Lena Park", "Email", "High"]);
  });

  test("prefix words are absorbed into the token range", () => {
    const input = "Report due by oct 20 at 3:30 pm";
    const { tokens } = parseQuickAdd(input, ctx);
    expect(tokens.map((t) => input.slice(t.start, t.end))).toEqual(["due by oct 20", "at 3:30 pm"]);
    expect(tokens.map((t) => t.display)).toEqual(["Tue, Oct 20", "3:30 PM"]);
  });

  test("quoted labels and repeat tokens", () => {
    const input = '#"Follow up" every mon and thu';
    const { tokens } = parseQuickAdd(input, ctx);
    expect(tokens).toEqual([
      { start: 0, end: 12, kind: "label", value: "l_follow", display: "Follow up" },
      { start: 13, end: 30, kind: "repeat", value: "weekly:1,4", display: "Every Mon & Thu" },
    ]);
  });

  test("tokens are sorted even when matched out of order", () => {
    const input = 'Plan #"Follow up" daily';
    const { tokens } = parseQuickAdd(input, ctx);
    expect(tokens.map((t) => t.kind)).toEqual(["label", "repeat"]);
  });
});
