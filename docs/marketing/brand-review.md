# Brand review: landing and marketing page copy

*Output of the `marketing:brand-review` skill, 2026-11-06. Reviewed `docs/marketing/landing-copy.md` against the Voice section of `docs/site-brief.md`, with the user's request for a sharper, bolder tone. Fixes marked "applied" are already in `landing-copy.md`.*

## Summary

The draft fits the brand well. Headlines are shorter and harder-edged than today's site without using any banned hype word, and social proof is replaced by checkable product facts (changelog, open pricing, dated comparisons). The risks are a handful of claims the product can't prove ("read in five seconds", "don't outgrow"), one line that reads as a jab at competitors, and competitor comparisons in hero-adjacent sections that need a date and a source on the page.

## Findings

| Issue | Location | Severity | Suggestion |
|---|---|---|---|
| Unprovable claim: "Emails redesigned to read in five seconds" | Section 6 | High | "One branded layout for every email, with the task and the next step up top." **Applied** |
| Competitor price/plan claims without date or source | Section 1 ("Trello asks for Premium… Asana asks for Starter") | High | Keep, but render with "As of November 2026" and links to the compare pages, which carry sources. **Applied** |
| "The task app small teams don't outgrow" (H1 option 3) | Hero | Medium | Overclaims; Asana is stronger for portfolios and goals (our own compare page says so). Drop the option. **Applied** |
| "No mystery limits." | Section 3 | Medium | Implies competitors hide limits: disparaging and unsourced. Replace with "You see the count." **Applied** |
| "Keni beside your work" listed under iPhone | Section 5 | Medium | The changelog says Keni opens beside your work on iPad; on iPhone, Keni sits in the bottom bar. **Applied** |
| "Work arrives on its own." | Section 4 | Low | Slightly overstated (forms and email need setup). Keep as a headline; the body says how. |
| Date format "23 October", "23 Oct 2026" | Hero, Section 7 | Low | American English: "October 23, 2026". **Applied** |
| "Fair after that" | Pricing | Low | Subjective but defensible with per-member pricing and free guests shown next to it. Keep. |
| "Download on the App Store" | Section 5 | Low | Apple's marketing guidelines want the official badge (or this exact wording) and a working link. The App Store URL isn't in the repo yet; ship the badge only once `APP_STORE_URL` is set. |
| Plan gates | Section 2 | Low | Correct: formulas, one task on several boards and timesheets need Pro (`features.reports`); backups need Business. Keep the labels. |

## Revised sections

**Section 6 body**
- Before: "Emails redesigned to read in five seconds. No double alerts."
- After: "Every email shares one clean layout, with the task and the next step up top. If you've already read it in the app, we don't email it."

**Section 1 body**
- Before: "Trello asks for Premium for Table and Timeline; Asana asks for Starter. Taskeni asks for nothing."
- After: "Trello puts Table and Timeline on Premium; Asana puts Timeline on Starter. Taskeni puts them on Free. *As of November 2026, see the comparisons.*"

**Section 3 close**
- Before: "every request is metered in credits you can see. No mystery limits."
- After: "every request is metered in credits, and you see the count."

**Hero options**
- Removed: "The task app small teams don't outgrow."

## Legal and compliance flags

1. **Comparative claims** (Trello, Asana plans and prices): must carry the check date and link to sources. The compare pages already list sources; the home section links to them. Recheck prices before each deploy.
2. **No testimonials, logos, user counts or ratings** anywhere. Section 7 says so plainly. Pass.
3. **Security:** no SOC 2, ISO 27001 or HIPAA claims. Pass.
4. **AI:** never "unlimited AI"; credits stated as metered. Pass.
5. **Apple trademarks:** "iPhone", "iPad", "Mac", "App Store" used as product names, not as part of our name. Use the official App Store badge when the link is set.
