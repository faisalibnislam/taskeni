import { describe, expect, test } from "vitest";
import type { ErrorEvent } from "@sentry/nextjs";
import { scrubBreadcrumb, scrubEvent, stripQuery } from "./options";

describe("Sentry privacy scrubbing", () => {
  test("query strings and fragments are dropped from URLs", () => {
    expect(stripQuery("https://app.taskeni.app/invite/abc?t=secret#x")).toBe("https://app.taskeni.app/invite/abc");
    expect(stripQuery("/b/1")).toBe("/b/1");
  });

  test("events keep only the user id, and no cookies, bodies or private headers", () => {
    const e = scrubEvent({
      type: undefined,
      user: { id: "u1", email: "a@b.c", ip_address: "1.2.3.4", username: "amy" },
      request: { url: "https://app.taskeni.app/verify?token=abc", query_string: "token=abc", cookies: { s: "1" }, data: "{}", headers: { cookie: "s=1", authorization: "Bearer x", "user-agent": "UA", referer: "https://x/y?z=1" } },
      breadcrumbs: [
        { category: "console", level: "log", message: "task title" },
        { category: "console", level: "error", message: "boom", data: { arguments: ["task title"] } },
        { category: "navigation", data: { from: "/a?x=1", to: "/b?y=2" } },
      ],
    } as ErrorEvent)!;
    expect(e.user).toEqual({ id: "u1" });
    expect(e.request).toEqual({ url: "https://app.taskeni.app/verify", headers: { "user-agent": "UA", referer: "https://x/y" } });
    expect(e.breadcrumbs).toHaveLength(2);
    expect(e.breadcrumbs![0].data).toBeUndefined();
    expect(e.breadcrumbs![1].data).toEqual({ from: "/a", to: "/b" });
  });

  test("an anonymous event has no user at all", () => {
    expect(scrubEvent({ type: undefined, user: { email: "a@b.c" } } as ErrorEvent)!.user).toBeUndefined();
    expect(scrubBreadcrumb({ category: "ui.click", message: "button" })).toEqual({ category: "ui.click", message: "button" });
  });
});
