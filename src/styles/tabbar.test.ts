/* Phones: the floating tab bar must not cover the end of a board. The views set their padding inline,
   so the room for the bar only applies with !important; without it the new-task box opened under the bar. */
import { readFileSync } from "node:fs";
import { expect, test } from "vitest";

const read = (p: string) => readFileSync(new URL(p, import.meta.url), "utf8");

test("board views reserve room for the phone tab bar over their inline padding", () => {
  const css = read("./skin.css");
  expect(css).toMatch(/@media \(max-width: 599px\) \{[^\n]*\.tkboard, \.tk-tabroom \{ padding-bottom: calc\(96px[^}]*!important/);
  expect(css).toMatch(/\[data-size="compact"\] :is\(\.tkboard, \.tk-tabroom\) \{ padding-bottom: calc\(96px[^}]*!important/);
  // List, Table and Timeline; Calendar has its own file. The Board view and its rows carry .tkboard.
  expect(read("../app-view/generated/ScrBoard.jsx").match(/className="tk-tabroom"/g)).toHaveLength(3);
  expect(read("../app-view/features/board/BoardCalendar.jsx")).toContain('className="tk-tabroom"');
});
