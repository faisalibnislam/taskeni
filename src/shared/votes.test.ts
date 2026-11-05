import { describe, expect, test } from "vitest";
import { isVoteEmail, sortByVotes, voteCount, voteEmail, voterLine, votesByTask } from "./votes";

describe("votes", () => {
  test("groups rows per task, people by id and visitors as a count", () => {
    const v = votesByTask([
      { taskId: "t1", voterKind: "member", voterId: "u1" },
      { taskId: "t1", voterKind: "member", voterId: "u1" },
      { taskId: "t1", voterKind: "public", voterId: "h1" },
      { taskId: "t2", voterKind: "public", voterId: "h2" },
    ]);
    expect(v.t1).toEqual({ id: "t1", ids: ["u1"], pub: 1 });
    expect(voteCount(v.t1)).toBe(2);
    expect(voteCount(v.t2)).toBe(1);
    expect(voteCount(undefined)).toBe(0);
  });

  test("sorts most votes first and keeps ties in order", () => {
    const votes = { b: { id: "b", ids: ["u"], pub: 2 }, c: { id: "c", ids: ["u"], pub: 0 } };
    expect(sortByVotes([{ id: "a" }, { id: "c" }, { id: "b" }, { id: "d" }], votes).map((x) => x.id)).toEqual(["b", "c", "a", "d"]);
  });

  test("names voters", () => {
    expect(voterLine([], 0)).toBe("No votes yet");
    expect(voterLine(["Ana"], 0)).toBe("Ana");
    expect(voterLine([], 1)).toBe("1 visitor");
    expect(voterLine(["Ana", "Ben"], 2)).toBe("Ana, Ben and 2 visitors");
  });

  test("emails", () => {
    expect(voteEmail("  Ana@Example.COM ")).toBe("ana@example.com");
    expect(isVoteEmail("ana@example.com")).toBe(true);
    expect(isVoteEmail("ana@example")).toBe(false);
  });
});
