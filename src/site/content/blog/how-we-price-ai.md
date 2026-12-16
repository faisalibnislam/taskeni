---
title: How we price Keni AI
seoTitle: How we price Keni AI credits and plans
description: Each Keni AI request has a real model cost. How we count it in credits, what each plan includes, how top-ups are priced, and what data gets sent.
date: 2026-10-15
tags: ai, pricing, transparency
pages: /features/ai
---

Keni AI is optional in Taskeni. It summarizes long threads, suggests steps for a task, turns meeting notes into tasks and writes a weekly recap, and soon it will answer questions about your work and search by meaning. Every request is a paid call to a model provider, and we pass that cost on as credits on your plan.

## Where the cost comes from

Keni AI runs on hosted models from a third-party provider, listed on our [subprocessors](/legal/subprocessors) page, billed by the token (roughly three quarters of a word). Input tokens are what we send, such as the task, comments and instructions. Output tokens are what comes back, and the model's internal reasoning counts as output.

A fast, light model handles catching up on a task, the Home briefing and turning notes into tasks. A larger model writes suggested steps and the weekly recap. An embeddings model powers Keni AI search.

In October 2026 the list prices per million tokens were $0.30 input and $2.50 output for the light model, $1.50 input and $7.50 output for the larger model, and $0.20 for embeddings. The larger model's price is scheduled to rise on January 1, 2027, and we already calculate with the 2027 price.

Some requests are 20 times the size of others. A flat price with Keni AI included would have to be set for the heaviest users or come with a hidden cap, so we count each request instead.

## What a credit is

One Keni AI credit is $0.0024 of model cost at list price, about 1,000 tokens of typical use on the larger model. After each request, Taskeni records the model and its input and output tokens and works out the credits from that model's price. Nothing is estimated in advance or rounded up; the smallest charge is a hundredth of a credit.

Typical requests:

- Meeting notes into tasks (light model): about 1,500 tokens in and 400 out, roughly 0.6 credits.
- Catching up on a task with a few dozen comments (light model): about 3,000 in and 300 out, roughly 0.7 credits.
- Suggested steps (larger model): about 1,000 in and 400 out including reasoning, roughly 2 credits.
- A weekly recap (larger model): about 2,000 in and 300 out, a little over 2 credits.

## What each plan includes

Allowances renew on the 1st of each month. Free has 100 credits per workspace, enough to try the helpers. Pro has 300 credits per member and Business 1,000 per member, pooled across the workspace, so a ten-person Pro team shares 3,000.

In model cost, 300 credits is $0.72 a month and 1,000 credits is $2.40. Those amounts are built into the plan prices with hosting, email, storage, payment fees and a share of the Free plan's cost. Pro and Business are on sale now, and Pro starts with a 14-day free trial. See [pricing](/pricing).

When a workspace runs out, Keni AI pauses until the 1st and everyone sees a short notice. Boards, search, integrations and the MCP server keep working. Owners and admins see credits used, the allowance and any top-up balance in Settings → Workspace.

## Top-ups

On any plan, owners and admins can buy packs in Settings → Plan & billing: 1,000 credits for $4, 5,000 for $20 or 10,000 for $40. Top-up credits are used after the monthly allowance and don't expire.

1,000 credits is $2.40 of model cost. Our payment provider takes roughly 7% plus a fixed amount per purchase, which leaves a little over 30% above model cost. Plan prices follow the same rule: every price stays at least 30% above our cost to serve after payment fees, and an automated test fails if one drops below. If the provider's prices change a lot, we'll change the credit size or the top-up price and say so on the [changelog](/changelog).

## Off until you turn it on

New workspaces start with Keni AI off, and an owner or admin turns it on in Settings → Workspace. Until then no workspace data goes to the model provider, search is keyword only and the Keni AI buttons are hidden. Turning it off stops all requests immediately.

## What we send

- Catch me up on a task: the title and description (up to about 4,000 characters), and up to the last 60 comments and 60 activity entries with their authors' names.
- Catch me up on Home: up to 250 recent activity lines from boards you can see, with task titles and board names.
- Suggest steps: the task's title, description, board name and existing checklist items.
- Notes into tasks: the text you pasted (up to 12,000 characters), the names of people who can see the board, its labels and today's date.
- Weekly recap: the week's counts, board names, and the titles of up to five finished and five overdue tasks per board.
- Keni AI search: the text of tasks and comments to build the index, and the words you search for.

We never send passwords, file contents or anything from boards you can't see, because requests run as you.

Workspace content is labeled as data and the model is told not to follow instructions inside it, which makes it harder for a pasted email to steer the output. Summaries must cite real comments or tasks or the point is dropped, suggested assignees must match a real person on the board, and dates must be valid. Nothing is applied until you review it and click to apply.

## Using your own assistant

If you already pay for Claude, ChatGPT or Cursor, connect it through our [MCP server](/features/mcp), which is on every plan. The assistant runs on your account and Taskeni only answers its tool calls, so it uses no Keni AI credits.

## What we won't do

We won't advertise "unlimited" Keni AI, because every request costs something. We won't turn it on for you, and we won't change how credits are counted without saying so first.

Questions, or numbers you think are wrong: [support@taskeni.app](mailto:support@taskeni.app). The helpers are on the [Keni AI feature page](/features/ai).
