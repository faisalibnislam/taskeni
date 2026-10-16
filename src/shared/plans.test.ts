import { describe, expect, test } from "vitest";
import { creditsFor, floorPrice, markupAt, MIN_MARKUP, PLANS, TOPUP_PACKS, topupMarkup } from "./plans";

describe("pricing keeps the minimum markup on cost", () => {
  for (const plan of [PLANS.pro, PLANS.business]) {
    test(`${plan.name}: yearly and monthly prices clear cost + ${MIN_MARKUP * 100}%`, () => {
      expect(plan.priceYearly!).toBeGreaterThanOrEqual(floorPrice(plan));
      expect(markupAt(plan, plan.priceYearly!, 12)).toBeGreaterThanOrEqual(MIN_MARKUP);
      expect(markupAt(plan, plan.priceMonthly!, 1)).toBeGreaterThanOrEqual(MIN_MARKUP);
    });
  }
  test("AI top-ups clear cost + markup after fees", () => {
    expect(topupMarkup()).toBeGreaterThanOrEqual(MIN_MARKUP);
  });
  for (const pack of TOPUP_PACKS) {
    test(`the ${pack.credits.toLocaleString("en-US")}-credit pack clears cost + markup after fees`, () => {
      expect(topupMarkup(pack)).toBeGreaterThanOrEqual(MIN_MARKUP);
    });
  }
});

describe("AI credits follow real cost", () => {
  test("the lite model costs less than Flash for the same tokens", () => {
    expect(creditsFor("gemini-3.5-flash-lite", 2000, 400)).toBeLessThan(creditsFor("gemini-3.8-flash", 2000, 400));
  });
  test("unknown models bill at the dearest rate", () => {
    expect(creditsFor("some-new-model", 2000, 400)).toBe(creditsFor("gemini-3.8-flash", 2000, 400));
  });
});
