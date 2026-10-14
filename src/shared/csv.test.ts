import { describe, expect, it } from "vitest";
import { csvField, csvToTaskDrafts, fmtHM, parseCsv, parseDateCell, parseTimeCell, tasksToCsv, toCsv, type CsvBoard, type CsvList, type CsvTask, type CsvUser } from "./csv";

const BOM = "﻿";

const board: CsvBoard = {
  id: "b1",
  name: "Launch",
  listOrder: ["l2", "l1"],
  labels: [
    { id: "lb1", name: "Bug", tone: "danger" },
    { id: "lb2", name: "Design", tone: "lavender" },
  ],
  fields: [
    { id: "f1", name: "Size", type: "select", options: ["S", "M", "L"] },
    { id: "f2", name: "Approved", type: "checkbox" },
    { id: "f3", name: "Points", type: "number" },
  ],
};
const lists: CsvList[] = [
  { id: "l1", name: "Doing", boardId: "b1" },
  { id: "l2", name: "To do", boardId: "b1" },
  { id: "lx", name: "Elsewhere", boardId: "b2" },
];
const users: CsvUser[] = [
  { id: "u1", name: "Ada Lovelace", email: "ada@example.com" },
  { id: "u2", name: "Grace Hopper", email: "grace@example.com" },
];
const task = (over: Partial<CsvTask> = {}): CsvTask => ({
  id: "t1",
  key: "LCH-1",
  boardId: "b1",
  listId: "l1",
  title: "Write copy",
  description: "",
  assigneeIds: [],
  priority: "none",
  labelIds: [],
  startDate: null,
  dueDate: null,
  dueTime: null,
  done: false,
  estimate: null,
  timeLogs: [],
  custom: {},
  ...over,
});

describe("toCsv", () => {
  it("prefixes a BOM and uses CRLF line endings", () => {
    const out = toCsv([["a", "b"], ["c", "d"]]);
    expect(out).toBe(BOM + "a,b\r\nc,d\r\n");
  });

  it("quotes commas, quotes, CR, LF and edge spaces; doubles embedded quotes", () => {
    expect(csvField("a,b")).toBe('"a,b"');
    expect(csvField('say "hi"')).toBe('"say ""hi"""');
    expect(csvField("line1\nline2")).toBe('"line1\nline2"');
    expect(csvField("a\rb")).toBe('"a\rb"');
    expect(csvField(" lead")).toBe('" lead"');
    expect(csvField("trail ")).toBe('"trail "');
    expect(csvField("plain text")).toBe("plain text");
  });

  it("renders null/undefined as empty and numbers/booleans as text", () => {
    expect(toCsv([[null, undefined, 3, 1.5, true, false]])).toBe(BOM + ",,3,1.5,true,false\r\n");
  });

  it("neutralises formula injection", () => {
    expect(csvField("=SUM(A1:A2)")).toBe("'=SUM(A1:A2)");
    expect(csvField("+1 555")).toBe("'+1 555");
    expect(csvField("-cmd|' /C calc'!A0")).toBe("'-cmd|' /C calc'!A0");
    expect(csvField("@risk")).toBe("'@risk");
    expect(csvField("\tx")).toBe("'\tx");
    expect(csvField("\rx")).toBe("\"'\rx\"");
    expect(csvField('=HYPERLINK("http://x","y")')).toBe('"\'=HYPERLINK(""http://x"",""y"")"');
  });

  it("leaves plain negative numbers alone", () => {
    expect(csvField(-5)).toBe("-5");
    expect(csvField("-12.75")).toBe("-12.75");
    expect(csvField("-1-1")).toBe("'-1-1");
  });
});

describe("parseCsv", () => {
  it("round-trips awkward values through toCsv", () => {
    const rows = [
      ["Title", "Notes"],
      ['He said "go"', "a,b,c"],
      ["multi\nline", "crlf\r\ninside"],
      ["", " spaced "],
      ["日本語 🚀", "Ünïcödé, é"],
    ];
    expect(parseCsv(toCsv(rows))).toEqual(rows);
  });

  it("handles LF and CRLF, trailing newline and empty fields", () => {
    expect(parseCsv("a,,c\nd,e,\n")).toEqual([["a", "", "c"], ["d", "e", ""]]);
    expect(parseCsv("a,b\r\nc,d")).toEqual([["a", "b"], ["c", "d"]]);
    expect(parseCsv("x\ry")).toEqual([["x"], ["y"]]);
  });

  it("strips the BOM and handles an empty quoted final field", () => {
    expect(parseCsv(BOM + 'h1,h2\r\nv,""')).toEqual([["h1", "h2"], ["v", ""]]);
    expect(parseCsv("")).toEqual([]);
  });

  it("keeps stray quotes inside unquoted fields literally", () => {
    expect(parseCsv('5" screen,ok')).toEqual([['5" screen', "ok"]]);
  });
});

describe("date and time parsing", () => {
  it("accepts the documented date formats", () => {
    expect(parseDateCell("2026-10-14")?.date).toBe("2026-10-14");
    expect(parseDateCell("10/14/2026")?.date).toBe("2026-10-14");
    expect(parseDateCell("1/2/2026")?.date).toBe("2026-01-02");
    expect(parseDateCell("14 Oct 2026")?.date).toBe("2026-10-14");
    expect(parseDateCell("3 September 2026")?.date).toBe("2026-09-03");
    expect(parseDateCell("Oct 14 2026")?.date).toBe("2026-10-14");
    expect(parseDateCell("October 14, 2026")?.date).toBe("2026-10-14");
    expect(parseDateCell("Sept 1, 2026")?.date).toBe("2026-09-01");
  });

  it("rejects impossible or unknown dates", () => {
    expect(parseDateCell("2026-02-30")).toBeNull();
    expect(parseDateCell("2/29/2025")).toBeNull();
    expect(parseDateCell("2/29/2024")?.date).toBe("2024-02-29");
    expect(parseDateCell("14 Octember 2026")).toBeNull();
    expect(parseDateCell("tomorrow")).toBeNull();
    expect(parseDateCell("14.10.2026")).toBeNull();
  });

  it("picks up a trailing time and parses 12h/24h times", () => {
    expect(parseDateCell("2026-10-14 14:30")).toEqual({ date: "2026-10-14", time: "14:30" });
    expect(parseDateCell("Oct 14, 2026 2:15 pm")).toEqual({ date: "2026-10-14", time: "14:15" });
    expect(parseTimeCell("9:05")).toBe("09:05");
    expect(parseTimeCell("12am")).toBe("00:00");
    expect(parseTimeCell("12:30 PM")).toBe("12:30");
    expect(parseTimeCell("25:00")).toBeNull();
  });

  it("formats minutes as h:mm", () => {
    expect(fmtHM(90)).toBe("1:30");
    expect(fmtHM(5)).toBe("0:05");
    expect(fmtHM(600)).toBe("10:00");
    expect(fmtHM(null)).toBe("");
  });
});

describe("tasksToCsv", () => {
  const t1 = task({
    assigneeIds: ["u1", "u2"],
    labelIds: ["lb2", "lb1"],
    priority: "high",
    startDate: "2026-10-01",
    dueDate: "2026-10-14",
    dueTime: "17:00",
    estimate: 90,
    timeLogs: [{ minutes: 20 }, { minutes: 45 }],
    description: "Line one\nLine two, with comma",
    custom: { f1: "M", f2: true, f3: 8 },
  });
  const t2 = task({ id: "t2", key: "LCH-2", listId: "l2", title: "=cmd()", done: true });

  it("writes the documented columns and one per custom field", () => {
    const rows = parseCsv(tasksToCsv({ tasks: [t1], boards: { b1: board }, lists, users }));
    expect(rows[0]).toEqual([
      "Key", "Title", "Board", "List", "Status", "Assignees", "Assignee emails", "Labels", "Priority",
      "Start date", "Due date", "Due time", "Estimate (h:mm)", "Tracked (h:mm)", "Description",
      "Size", "Approved", "Points",
    ]);
    expect(rows[1]).toEqual([
      "LCH-1", "Write copy", "Launch", "Doing", "Open", "Ada Lovelace; Grace Hopper", "ada@example.com; grace@example.com",
      "Design; Bug", "High", "2026-10-01", "2026-10-14", "17:00", "1:30", "1:05", "Line one\nLine two, with comma",
      "M", "Yes", "8",
    ]);
  });

  it("marks done tasks, prints No for unset checkboxes and guards formula titles", () => {
    const csv = tasksToCsv({ tasks: { t1, t2 }, boards: [board], lists, users });
    const rows = parseCsv(csv);
    expect(rows[2][4]).toBe("Done");
    expect(rows[2][1]).toBe("'=cmd()");
    expect(rows[2][16]).toBe("No");
    expect(rows[2][15]).toBe("");
    expect(rows[2][8]).toBe("");
  });

  it("merges same-named fields across boards and disambiguates clashes", () => {
    const b2: CsvBoard = { id: "b2", name: "Ops", labels: [], fields: [{ id: "g1", name: "Size", type: "select" }, { id: "g2", name: "Points", type: "text" }] };
    const tOps = task({ id: "t3", boardId: "b2", listId: "lx", custom: { g1: "L", g2: "lots" } });
    const rows = parseCsv(tasksToCsv({ tasks: [t1, tOps], boards: [board, b2], lists, users }));
    expect(rows[0].slice(15)).toEqual(["Size", "Approved", "Points", "Points (Ops)"]);
    expect(rows[2].slice(15)).toEqual(["L", "", "", "lots"]);
  });

  it("uses an explicit fields list when given", () => {
    const rows = parseCsv(tasksToCsv({ tasks: [t1], boards: [board], lists, users, fields: [board.fields![1]] }));
    expect(rows[0].slice(15)).toEqual(["Approved"]);
    expect(rows[1][15]).toBe("Yes");
  });
});

describe("csvToTaskDrafts", () => {
  const ctx = { board, lists, users };

  it("round-trips an export back into drafts", () => {
    const t2 = task({ id: "t2", listId: "l2", title: "=cmd()", labelIds: ["lb1"], assigneeIds: ["u2"], priority: "urgent", dueDate: "2026-11-01" });
    const t1 = task({ title: "Ünïcode 🚀, \"quoted\"", description: "a\nb", dueDate: "2026-10-14", dueTime: "09:30", startDate: "2026-10-10" });
    const csv = tasksToCsv({ tasks: [t1, t2], boards: [board], lists, users });
    const { drafts, warnings } = csvToTaskDrafts(csv, ctx);
    expect(warnings).toEqual(["Ignored columns: Size, Approved, Points."]);
    expect(drafts).toEqual([
      { title: 'Ünïcode 🚀, "quoted"', listId: "l1", assigneeIds: [], labelIds: [], priority: "none", startDate: "2026-10-10", dueDate: "2026-10-14", dueTime: "09:30", description: "a\nb" },
      { title: "=cmd()", listId: "l2", assigneeIds: ["u2"], labelIds: ["lb1"], priority: "urgent", startDate: null, dueDate: "2026-11-01", dueTime: null, description: "" },
    ]);
  });

  it("matches header aliases case-insensitively", () => {
    const csv = "NAME,deadline,OWNER,Tags,Column,Notes,priority\nShip it,10/14/2026,Ada Lovelace,bug; DESIGN,doing,Some notes,Low\n";
    const { drafts, warnings } = csvToTaskDrafts(csv, ctx);
    expect(warnings).toEqual([]);
    expect(drafts[0]).toMatchObject({ title: "Ship it", dueDate: "2026-10-14", assigneeIds: ["u1"], labelIds: ["lb1", "lb2"], listId: "l1", description: "Some notes", priority: "low" });
  });

  it("supports Task / Due date / Assignees / Label / Status / Description aliases", () => {
    const csv = "Task,Due date,Assignees,Label,Status,Description\nA,14 Oct 2026,grace@example.com,Bug,To do,x\n";
    const { drafts } = csvToTaskDrafts(csv, ctx);
    expect(drafts[0]).toMatchObject({ title: "A", dueDate: "2026-10-14", assigneeIds: ["u2"], labelIds: ["lb1"], listId: "l2", description: "x" });
  });

  it("matches assignees by email before name", () => {
    const tricky: CsvUser[] = [...users, { id: "u3", name: "ada@example.com", email: "other@example.com" }];
    const { drafts } = csvToTaskDrafts("Title,Assignee\nT,ADA@example.com\n", { board, lists, users: tricky });
    expect(drafts[0].assigneeIds).toEqual(["u1"]);
  });

  it("sends unknown lists to the board's first list with a warning", () => {
    const { drafts, warnings } = csvToTaskDrafts("Title,List\nT,Backlog\n", ctx);
    expect(drafts[0].listId).toBe("l2"); // first in listOrder, not in the lists array
    expect(warnings).toEqual(['Row 2: list "Backlog" not found, added to "To do".']);
  });

  it("warns about unknown labels, assignees, priorities and dates without creating anything", () => {
    const csv = "Title,Labels,Assignee,Priority,Due\nT,Bug;Marketing,Nobody,Critical,next week\n";
    const { drafts, warnings } = csvToTaskDrafts(csv, ctx);
    expect(drafts[0]).toMatchObject({ labelIds: ["lb1"], assigneeIds: [], priority: "none", dueDate: null });
    expect(warnings).toEqual([
      'Row 2: assignee "Nobody" not found, skipped.',
      'Row 2: label "Marketing" doesn\'t exist on this board, skipped.',
      'Row 2: priority "Critical" not recognised, set to None.',
      'Row 2: due date "next week" isn\'t a date we understand (use YYYY-MM-DD), skipped.',
    ]);
  });

  it("skips blank rows and rows without a title", () => {
    const { drafts, warnings } = csvToTaskDrafts("Title,Notes\n\nA,1\n,orphan\n,\nB,2\n", ctx);
    expect(drafts.map((d) => d.title)).toEqual(["A", "B"]);
    expect(warnings).toEqual(["Row 4: no title, skipped."]);
  });

  it("reports a missing title column and an empty file", () => {
    expect(csvToTaskDrafts("Foo,Bar\n1,2\n", ctx)).toEqual({ drafts: [], warnings: ['No title column found. Add a column named "Title", "Name" or "Task".'] });
    expect(csvToTaskDrafts("", ctx).warnings).toEqual(["The file is empty."]);
  });

  it("handles due times, including one embedded in the due date and a time without a date", () => {
    const csv = "Title,Due,Due time\nA,2026-10-14 08:00,\nB,2026-10-14,3:45 pm\nC,,10:00\n";
    const { drafts, warnings } = csvToTaskDrafts(csv, ctx);
    expect(drafts.map((d) => [d.dueDate, d.dueTime])).toEqual([["2026-10-14", "08:00"], ["2026-10-14", "15:45"], [null, null]]);
    expect(warnings).toEqual(["Row 4: due time ignored because there is no due date."]);
  });

  it("drops a start date that falls after the due date", () => {
    const { drafts, warnings } = csvToTaskDrafts("Title,Start date,Due\nA,2026-10-20,2026-10-14\n", ctx);
    expect(drafts[0].startDate).toBeNull();
    expect(warnings).toEqual(["Row 2: start date is after the due date, start date dropped."]);
  });

  it("parses a spreadsheet export with BOM, CRLF and quoted multi-line notes", () => {
    const csv = BOM + 'Title,Notes\r\n"Plan, then ship","Step 1\r\nStep 2"\r\n';
    const { drafts } = csvToTaskDrafts(csv, ctx);
    expect(drafts).toHaveLength(1);
    expect(drafts[0]).toMatchObject({ title: "Plan, then ship", description: "Step 1\r\nStep 2", listId: "l2" });
  });
});
