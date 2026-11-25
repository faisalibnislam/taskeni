/*
 * The local "Taskeni Team" workspace, rebuilt as a believable 59-person software company for
 * testing and for marketing screenshots (landing and help pages): a year of work on 15 boards,
 * busiest in the last month, with comments and @mentions, time logs, estimates, subtasks, blockers,
 * checklists, labels and notifications. People's track records are mixed on purpose (some doing
 * great, most on track, some needing support, a few too new to judge) so the Team page's ranking
 * has something to show.
 *
 * Local only: refused unless the deployment has DEV_SEED_ALLOWED=1. Photos are added separately by
 * scripts/seed-team.mjs from a local folder (they are never committed).
 *
 *   npx convex run devTeam:wipeTeam '{"wsId":"ws_mv6fntti_0iyrv"}'
 *   npx convex run devTeam:seedTeam '{"wsId":"ws_mv6fntti_0iyrv"}'
 *   node scripts/seed-team.mjs "<folder with User Avatar 10.jpg … 68.jpg>"
 */
import { v } from "convex/values";
import { internalAction, internalMutation, type QueryCtx } from "./_generated/server";
import { internal } from "./_generated/api";
import type { Id } from "./_generated/dataModel";
import { settledAtOf } from "./lib/settled";
import { setTaskSeq } from "./lib/taskSeq";
import { BOARD_COLOR_KEYS } from "../src/shared/boardColors";

const DAY = 86400e3;
const OWNER_EMAIL = "priya@taskeni.test";
const ADMIN_EMAIL = "dana@taskeni.test";

function guard() {
  if (process.env.DEV_SEED_ALLOWED !== "1") throw new Error("devTeam is disabled on this deployment (DEV_SEED_ALLOWED is not 1).");
}

// Small deterministic PRNG so every run builds the same workspace.
function rng(seed: number) {
  let s = seed >>> 0;
  return () => {
    s = (s + 0x6d2b79f5) >>> 0;
    let t = s;
    t = Math.imul(t ^ (t >>> 15), t | 1);
    t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}

/* Track records: G doing great, T on track, S needs support, N new (too little work to judge). */
type Profile = "G" | "T" | "S" | "N";
type Dept = "Leadership" | "Product" | "Engineering" | "Design" | "Marketing" | "Sales" | "Support" | "People" | "Finance";
// [photo number, name, title, department, role, track record, colour]
type Person = [number, string, string, Dept, "owner" | "admin" | "member" | "guest", Profile, string];
export const ROSTER: Person[] = [
  [20, "Priya Raman", "Head of Product", "Leadership", "owner", "T", "orange"],
  [55, "Dana Fisk", "Design lead", "Design", "admin", "G", "teal"],
  [46, "Samuel Okonkwo", "VP of Engineering", "Leadership", "admin", "G", "blue"],
  [15, "Karim Haddad", "Head of Sales", "Leadership", "admin", "T", "purple"],
  [40, "Grace Adeyemi", "Head of People", "Leadership", "admin", "G", "green"],
  [29, "David Chen", "Senior product manager", "Product", "member", "G", "blue"],
  [61, "Kavya Reddy", "Product manager", "Product", "member", "T", "pink"],
  [47, "Sarah Mitchell", "Product analyst", "Product", "member", "T", "yellow"],
  [54, "Linh Nguyen", "Product manager", "Product", "member", "S", "orange"],
  [11, "Kenji Watanabe", "Senior engineer", "Engineering", "member", "G", "teal"],
  [13, "Arjun Mehta", "Backend engineer", "Engineering", "member", "T", "green"],
  [17, "Lukas Becker", "Frontend engineer", "Engineering", "member", "T", "yellow"],
  [21, "Marcus Bennett", "Staff engineer", "Engineering", "member", "G", "purple"],
  [25, "Diego Morales", "Mobile engineer", "Engineering", "member", "T", "orange"],
  [32, "Sione Tuilagi", "DevOps engineer", "Engineering", "member", "T", "blue"],
  [34, "Jamal Carter", "Backend engineer", "Engineering", "member", "S", "pink"],
  [36, "Rory Gallagher", "Frontend engineer", "Engineering", "member", "T", "green"],
  [42, "Rafael Santos", "QA engineer", "Engineering", "member", "G", "teal"],
  [43, "Mina Choi", "Mobile engineer", "Engineering", "member", "T", "purple"],
  [49, "Youssef Benali", "Junior engineer", "Engineering", "member", "N", "yellow"],
  [59, "Rohan Kapoor", "Data engineer", "Engineering", "member", "T", "orange"],
  [67, "Vikram Shah", "Engineering manager", "Engineering", "member", "T", "blue"],
  [68, "Oliver Hughes", "Frontend engineer", "Engineering", "member", "S", "green"],
  [51, "Erik Johansson", "Security engineer", "Engineering", "member", "T", "gray"],
  [12, "Claire O'Brien", "Product designer", "Design", "member", "G", "pink"],
  [18, "Mei Lin", "UX researcher", "Design", "member", "T", "teal"],
  [22, "Yuna Park", "Visual designer", "Design", "member", "T", "yellow"],
  [41, "Freya Nilsson", "Brand designer", "Design", "member", "S", "purple"],
  [53, "Mateo Silva", "Motion designer (contract)", "Design", "guest", "N", "orange"],
  [30, "Emma Larsen", "Marketing lead", "Marketing", "member", "T", "green"],
  [14, "Sofia Herrera", "Content strategist", "Marketing", "member", "G", "pink"],
  [24, "Layla Nasser", "Growth marketer", "Marketing", "member", "T", "orange"],
  [37, "Ananya Iyer", "Social media manager", "Marketing", "member", "T", "purple"],
  [57, "Daniela Costa", "SEO specialist", "Marketing", "member", "S", "teal"],
  [58, "Maya Fernandes", "Lifecycle marketer", "Marketing", "member", "T", "yellow"],
  [63, "Yasmin Aziz", "Copywriter (freelance)", "Marketing", "guest", "N", "pink"],
  [64, "Michael Novak", "Account executive", "Sales", "member", "T", "blue"],
  [65, "Andre Thompson", "Account executive", "Sales", "member", "G", "green"],
  [62, "James Whitaker", "Sales engineer", "Sales", "member", "T", "gray"],
  [39, "Omar Farouk", "Sales development rep", "Sales", "member", "S", "orange"],
  [31, "Lucía Ramírez", "Partnerships manager", "Sales", "member", "T", "purple"],
  [60, "Tunde Bakare", "Account executive", "Sales", "member", "T", "teal"],
  [16, "Nia Johnson", "Support lead", "Support", "member", "G", "pink"],
  [26, "Aisha Rahman", "Support specialist", "Support", "member", "T", "green"],
  [45, "Isabella Rocha", "Support specialist", "Support", "member", "T", "yellow"],
  [56, "Kofi Asante", "Support specialist", "Support", "member", "N", "blue"],
  [52, "Imani Brooks", "Customer success manager", "Support", "member", "G", "purple"],
  [19, "Camila Duarte", "Support specialist", "Support", "member", "S", "orange"],
  [33, "Leila Karimi", "Recruiter", "People", "member", "T", "teal"],
  [66, "Meera Pillai", "People partner", "People", "member", "G", "pink"],
  [10, "Amara Okafor", "Recruiter", "People", "member", "T", "green"],
  [44, "Rajesh Kumar", "Finance lead", "Finance", "member", "G", "blue"],
  [38, "Carmen Ortiz", "Office manager", "Finance", "member", "T", "yellow"],
  [48, "Linda Wu", "Controller", "Finance", "member", "G", "purple"],
  [27, "Harpreet Singh", "Operations manager", "Finance", "member", "T", "orange"],
  [23, "Thomas Keller", "Legal counsel", "Finance", "member", "S", "gray"],
  [50, "Mariam Al-Sayed", "Finance analyst", "Finance", "member", "N", "teal"],
  [28, "Abena Owusu", "Operations coordinator", "Finance", "member", "T", "green"],
  [35, "Hana Sato", "IT administrator", "Finance", "member", "T", "blue"],
];

/** first.last@taskeni.test, ASCII only (Priya and Dana keep their own logins). */
export function rosterEmail(name: string) {
  if (name === "Priya Raman") return OWNER_EMAIL;
  if (name === "Dana Fisk") return ADMIN_EMAIL;
  return name.normalize("NFD").replace(/[̀-ͯ]/g, "").toLowerCase().replace(/[^a-z ]/g, "").trim().replace(/\s+/g, ".") + "@team.taskeni.test";
}

const CATEGORIES = [["cat_team_build", "Product & Engineering"], ["cat_team_growth", "Growth"], ["cat_team_ops", "Operations"]] as const;

type BoardDef = {
  name: string; icon: string; cat: 0 | 1 | 2; description: string; lists: string[]; review?: number; wip?: [number, number];
  crew: Dept[]; labels: [string, string][]; verbs: string[]; things: string[];
};
const BOARDS: BoardDef[] = [
  { name: "Product roadmap", icon: "flag", cat: 0, description: "What we're building next and why, from idea to shipped.", lists: ["Ideas", "Planned", "In progress", "In review", "Shipped"], review: 3,
    crew: ["Product", "Leadership", "Design"], labels: [["Q4", "blue"], ["Customer ask", "orange"], ["Strategic", "lavender"], ["Quick win", "teal"]],
    verbs: ["Spec", "Prioritise", "Scope", "Validate", "Write the brief for", "Plan the rollout of"], things: ["team analytics", "the Team page", "recurring tasks v2", "board templates", "guest access", "the mobile timer", "Slack digests", "custom fields", "the public API", "calendar sync", "bulk edit", "saved filters", "SSO for Business", "onboarding checklist", "workload view"] },
  { name: "Mobile app", icon: "zap", cat: 0, description: "The iPhone and Android apps: features, polish and releases.", lists: ["Backlog", "To do", "In progress", "In review", "Done"], review: 3, wip: [2, 6],
    crew: ["Engineering", "Design"], labels: [["iOS", "blue"], ["Android", "teal"], ["Bug", "danger"], ["Polish", "lavender"]],
    verbs: ["Build", "Fix", "Polish", "Test", "Ship", "Profile"], things: ["offline quick add", "push notifications", "the board view on small screens", "widget refresh", "Face ID sign-in", "task detail swipe actions", "dark mode contrast", "share extension", "the release build", "image uploads", "calendar view", "deep links", "launch time"] },
  { name: "Web app", icon: "monitor", cat: 0, description: "The web app: new features, performance and bugs.", lists: ["Backlog", "To do", "In progress", "In review", "Done"], review: 3, wip: [2, 6],
    crew: ["Engineering", "Design", "Product"], labels: [["Frontend", "blue"], ["Performance", "amber"], ["Bug", "danger"], ["Accessibility", "teal"]],
    verbs: ["Build", "Refactor", "Fix", "Speed up", "Add tests for", "Review"], things: ["the board drag and drop", "keyboard shortcuts", "the command palette", "table view sorting", "timeline zoom", "the settings menu", "comment mentions", "file previews", "the sidebar", "search results", "Home analytics", "CSV export", "focus states"] },
  { name: "Platform & API", icon: "settings", cat: 0, description: "Backend, API, infrastructure and security.", lists: ["Backlog", "To do", "In progress", "In review", "Done"], review: 3,
    crew: ["Engineering"], labels: [["API", "blue"], ["Infra", "gray"], ["Security", "danger"], ["Data", "lavender"]],
    verbs: ["Migrate", "Harden", "Document", "Monitor", "Upgrade", "Load-test"], things: ["the REST API", "webhooks", "rate limits", "the MCP server", "database indexes", "backups", "the auth service", "audit logging", "the job queue", "error alerts", "API keys", "the staging environment"] },
  { name: "Bugs & reliability", icon: "circle-alert", cat: 0, description: "Everything broken, from first report to verified fix.", lists: ["Triage", "Investigating", "Fixing", "Verifying", "Resolved"], review: 3,
    crew: ["Engineering", "Support"], labels: [["Sev 1", "danger"], ["Sev 2", "orange"], ["Regression", "lavender"], ["Customer reported", "amber"]],
    verbs: ["Fix", "Investigate", "Reproduce", "Patch"], things: ["the login redirect loop", "duplicate Slack alerts", "missing time logs in exports", "timezone drift on due dates", "slow board loads", "broken invite links", "the stuck sync badge", "attachments over 20 MB", "the calendar off-by-one", "password reset emails", "flaky tests in CI"] },
  { name: "Design studio", icon: "layout-grid", cat: 0, description: "Design work for the product and the site, reviewed before handoff.", lists: ["Backlog", "In progress", "Review", "Done"], review: 2,
    crew: ["Design", "Product"], labels: [["UI", "blue"], ["Brand", "orange"], ["Research", "teal"], ["Illustration", "lavender"]],
    verbs: ["Design", "Prototype", "Review", "Test", "Refine"], things: ["the Team page", "empty states", "the onboarding flow", "the pricing page", "icons for templates", "the mobile board", "email templates", "the help centre", "the brand guide", "illustrations for Home", "the settings layout"] },
  { name: "Website relaunch", icon: "link", cat: 1, description: "The new marketing site, page by page.", lists: ["Planned", "Building", "Review", "Live"], review: 2,
    crew: ["Marketing", "Design", "Engineering"], labels: [["Copy", "amber"], ["Design", "lavender"], ["Build", "blue"], ["SEO", "teal"]],
    verbs: ["Write", "Design", "Build", "Review", "Launch"], things: ["the home page", "the pricing page", "customer stories", "the features pages", "the changelog", "the download page", "the comparison pages", "the help centre", "the security page", "the about page"] },
  { name: "Content calendar", icon: "calendar", cat: 1, description: "Everything we publish, from first idea to live.", lists: ["Ideas", "Drafting", "Editing", "Scheduled", "Published"], review: 2,
    crew: ["Marketing"], labels: [["Blog", "blue"], ["Newsletter", "amber"], ["Video", "danger"], ["Guide", "teal"]],
    verbs: ["Draft", "Edit", "Publish", "Outline", "Record"], things: ["the monthly product notes", "how teams plan a quarter", "a guide to recurring work", "the customer story with Northlight", "the newsletter", "a webinar recap", "a post on remote standups", "a template roundup", "the year in review", "a guide to Keni AI"] },
  { name: "Marketing campaigns", icon: "sparkles", cat: 1, description: "Campaigns for the quarter: planned, live and wrapped.", lists: ["Planned", "In progress", "Live", "Wrapped"],
    crew: ["Marketing", "Sales"], labels: [["Paid", "danger"], ["Email", "amber"], ["Events", "lavender"], ["Partners", "teal"]],
    verbs: ["Plan", "Launch", "Report on", "Set up", "Brief"], things: ["the Q4 email sequence", "retargeting ads", "the partner webinar", "the launch week posts", "the conference booth", "the referral programme", "the product hunt launch", "the holiday campaign", "the case study ads"] },
  { name: "Sales pipeline", icon: "chart-column", cat: 1, description: "Deals from first call to signed.", lists: ["Lead", "Qualified", "Proposal", "Negotiation", "Won"], review: 3,
    crew: ["Sales"], labels: [["Enterprise", "lavender"], ["Mid-market", "blue"], ["Inbound", "teal"], ["Renewal", "amber"]],
    verbs: ["Demo for", "Send the proposal to", "Follow up with", "Close", "Renew"], things: ["Northlight", "Harbourline Studio", "Acme Logistics", "Fieldnote Co", "Ravel Type", "Meridian Labs", "Brightwater Health", "Oakridge Partners", "Lumen Retail", "Atlas Freight", "Copperleaf", "Blue Fern Studio"] },
  { name: "Customer support", icon: "inbox", cat: 1, description: "Customer questions and bugs, from first reply to solved.", lists: ["New", "Investigating", "Waiting on customer", "Solved"], review: 2,
    crew: ["Support"], labels: [["Billing", "amber"], ["Bug", "danger"], ["How-to", "teal"], ["Feature request", "lavender"]],
    verbs: ["Answer", "Escalate", "Follow up on", "Resolve"], things: ["a refund request", "an SSO question", "a seat change", "a bulk import", "a missing invoice", "a calendar sync issue", "a slow board", "an export question", "a permissions question", "a 2FA reset"] },
  { name: "Hiring pipeline", icon: "users", cat: 2, description: "Open roles and candidates, from application to offer.", lists: ["Applied", "Screen", "Interview", "Offer", "Hired"], review: 3,
    crew: ["People", "Leadership"], labels: [["Engineering", "blue"], ["Design", "lavender"], ["Sales", "teal"], ["Senior", "orange"]],
    verbs: ["Screen", "Interview", "Check references for", "Send the offer to", "Review the portfolio of"], things: ["a senior engineer", "a product designer", "a support specialist", "an account executive", "a data analyst", "an engineering manager", "a growth marketer", "a QA engineer"] },
  { name: "People & onboarding", icon: "user", cat: 2, description: "Onboarding, reviews and everything that keeps the team running well.", lists: ["To do", "In progress", "Done"],
    crew: ["People", "Leadership"], labels: [["Onboarding", "teal"], ["Reviews", "blue"], ["Benefits", "amber"], ["Culture", "lavender"]],
    verbs: ["Plan", "Run", "Update", "Prepare"], things: ["new-hire onboarding", "the quarterly reviews", "the benefits guide", "the team offsite", "the engagement survey", "the handbook", "the mentoring programme", "the learning budget"] },
  { name: "Finance & legal", icon: "file-text", cat: 2, description: "Budgets, contracts and the month-end close.", lists: ["To do", "In review", "Approved", "Done"], review: 1,
    crew: ["Finance", "Leadership"], labels: [["Budget", "amber"], ["Contract", "lavender"], ["Tax", "danger"], ["Audit", "blue"]],
    verbs: ["Review", "Approve", "Prepare", "Reconcile", "Renew"], things: ["the month-end close", "the Q4 budget", "the vendor contracts", "the sales tax filing", "the software subscriptions", "the expense policy", "the DPA template", "the insurance renewal", "the payroll report"] },
  { name: "Team operations", icon: "folder", cat: 2, description: "Office, IT and the requests that keep work moving.", lists: ["Requests", "In progress", "Done"],
    crew: ["Finance", "People"], labels: [["IT", "blue"], ["Office", "teal"], ["Travel", "amber"], ["Security", "danger"]],
    verbs: ["Set up", "Order", "Book", "Renew", "Sort out"], things: ["laptops for new hires", "the office move", "travel for the offsite", "password manager seats", "the meeting-room display", "the VPN rollout", "desk bookings", "the weekly metrics review"] },
];

const COMMENTS = [
  "Picked this up, first pass by tomorrow.", "Can we push this to next week? Blocked on review.", "Looks good to me, shipping it.",
  "I left a few notes in the doc.", "Customer confirmed it works now.", "This is bigger than we thought, splitting it up.",
  "Moved the due date after our sync.", "Need a second pair of eyes before this goes out.", "Done on my side, over to you.",
  "Quick update: halfway there.", "Pairing on this Thursday afternoon.", "Added the numbers from last month.",
];
const ASKS = ["can you take a look when you have a minute?", "could you review this today?", "do you have the latest numbers?", "can you confirm the scope?", "are you okay to own the next step?"];
const DESCRIPTIONS = [
  "Keep it small: the first version only needs the basics, and we'll iterate from feedback.",
  "Context and links are in the brief. Ping me if anything is unclear.",
  "Agreed in the weekly sync. Owner updates this card as it moves.",
  "Customer-facing, so it needs a review before it goes out.",
];

const iso = (ms: number) => new Date(ms).toISOString().slice(0, 10);

/** Removes Taskeni Team's work and everyone but the two test logins, a batch at a time. */
export const wipeBatch = internalMutation({
  args: { wsId: v.string() },
  returns: v.boolean(),
  handler: async (ctx, a) => {
    guard();
    for (const table of ["activity", "comments", "tasks", "lists", "boards", "boardCategories", "boardStars", "series", "automations", "invitations", "embeddings", "embedQueue"] as const) {
      const rows = await ctx.db.query(table).withIndex("by_ws", (q) => q.eq("wsId", a.wsId)).take(500);
      if (rows.length) { for (const r of rows) await ctx.db.delete(r._id); return true; }
    }
    const audit = await ctx.db.query("auditLog").withIndex("by_ws_and_at", (q) => q.eq("wsId", a.wsId)).take(500);
    if (audit.length) { for (const r of audit) await ctx.db.delete(r._id); return true; }
    const keep = new Set([OWNER_EMAIL, ADMIN_EMAIL]);
    const members = await ctx.db.query("members").withIndex("by_ws", (q) => q.eq("wsId", a.wsId)).take(200);
    let changed = false;
    for (const m of members) {
      const u = await ctx.db.get(m.userId as Id<"users">);
      if (u && keep.has(u.email || "")) {
        // Their notifications from the old data point at tasks that are gone.
        const notes = await ctx.db.query("notifications").withIndex("by_user", (q) => q.eq("userId", u._id)).take(500);
        for (const n of notes) if (n.wsId === a.wsId) { await ctx.db.delete(n._id); changed = true; }
        continue;
      }
      await ctx.db.delete(m._id);
      changed = true;
      if (u && (u.email || "").endsWith("@team.taskeni.test")) await ctx.db.delete(u._id);
      else if (u && u.currentWorkspaceId === a.wsId) await ctx.db.patch(u._id, { currentWorkspaceId: null });
    }
    return changed;
  },
});

export const wipeTeam = internalAction({
  args: { wsId: v.string() },
  returns: v.null(),
  handler: async (ctx, a) => {
    guard();
    while (await ctx.runMutation(internal.devTeam.wipeBatch, { wsId: a.wsId })) await new Promise((r) => setTimeout(r, 600));
    return null;
  },
});

/** The 59 people: Priya owner, Dana and three heads admins, two contractors as guests. */
export const seedPeople = internalMutation({
  args: { wsId: v.string() },
  returns: v.null(),
  handler: async (ctx, a) => {
    guard();
    const ws = await ctx.db.query("workspaces").withIndex("by_cid", (q) => q.eq("cid", a.wsId)).unique();
    if (!ws) throw new Error("No workspace " + a.wsId);
    const now = Date.now();
    const r = rng(59);
    let ownerId: Id<"users"> | null = null;
    for (let i = 0; i < ROSTER.length; i++) {
      const [, name, title, , role, profile, color] = ROSTER[i];
      const email = rosterEmail(name);
      let user = await ctx.db.query("users").withIndex("email", (q) => q.eq("email", email)).unique();
      if (user) await ctx.db.patch(user._id, { name, title, color, currentWorkspaceId: a.wsId });
      else user = await ctx.db.get(await ctx.db.insert("users", { name, title, color, email, currentWorkspaceId: a.wsId, timezone: "America/Los_Angeles" }));
      if (!user) continue;
      if (role === "owner") ownerId = user._id;
      // New people joined in the last three weeks; everyone else one to three years ago.
      const joinedAt = profile === "N" ? now - (8 + Math.floor(r() * 12)) * DAY : now - (380 + Math.floor(r() * 700)) * DAY;
      const existing = await ctx.db.query("members").withIndex("by_ws_and_user", (q) => q.eq("wsId", a.wsId).eq("userId", user._id)).unique();
      if (existing) await ctx.db.patch(existing._id, { role, joinedAt });
      else await ctx.db.insert("members", { wsId: a.wsId, userId: user._id, role, joinedAt });
    }
    await ctx.db.patch(ws._id, { name: "Taskeni Team", plan: "business", ...(ownerId ? { ownerId } : {}) });
    return null;
  },
});

/** Photos, by photo number (from scripts/seed-team.mjs). */
export const setAvatars = internalMutation({
  args: { items: v.array(v.object({ photo: v.number(), avatar: v.string() })) },
  returns: v.number(),
  handler: async (ctx, a) => {
    guard();
    let n = 0;
    for (const it of a.items) {
      const p = ROSTER.find((x) => x[0] === it.photo);
      if (!p) continue;
      const user = await ctx.db.query("users").withIndex("email", (q) => q.eq("email", rosterEmail(p[1]))).unique();
      if (user) { await ctx.db.patch(user._id, { avatar: it.avatar }); n++; }
    }
    return n;
  },
});

async function peopleOf(ctx: QueryCtx, wsId: string) {
  const members = await ctx.db.query("members").withIndex("by_ws", (q) => q.eq("wsId", wsId)).take(200);
  const byEmail = new Map<string, string>();
  for (const m of members) {
    const u = await ctx.db.get(m.userId);
    if (u?.email) byEmail.set(u.email, u._id as string);
  }
  return ROSTER.map((p) => ({ id: byEmail.get(rosterEmail(p[1])) as string, name: p[1], dept: p[3], profile: p[5], role: p[4] })).filter((p) => p.id);
}

export const seedBoards = internalMutation({
  args: { wsId: v.string() },
  returns: v.null(),
  handler: async (ctx, a) => {
    guard();
    const now = Date.now();
    const people = await peopleOf(ctx, a.wsId);
    const owner = people.find((p) => p.role === "owner") || people[0];
    for (let i = 0; i < CATEGORIES.length; i++) await ctx.db.insert("boardCategories", { cid: CATEGORIES[i][0], wsId: a.wsId, name: CATEGORIES[i][1], order: (i + 1) * 1024, createdBy: owner.id, createdAt: now - 300 * DAY });
    for (let b = 0; b < BOARDS.length; b++) {
      const d = BOARDS[b];
      const boardId = "b_team_" + b;
      const listIds = d.lists.map((_, i) => "l_team_" + b + "_" + i);
      await ctx.db.insert("boards", {
        cid: boardId, wsId: a.wsId, name: d.name, description: d.description, icon: d.icon, color: BOARD_COLOR_KEYS[(b * 5) % BOARD_COLOR_KEYS.length],
        visibility: "workspace", memberIds: [], labels: d.labels.map(([name, tone], i) => ({ id: "lb_team_" + b + "_" + i, name, tone })),
        listOrder: listIds, completionListId: listIds[listIds.length - 1], createdAt: now - 365 * DAY, creatorId: owner.id,
        categoryId: CATEGORIES[d.cat][0], sidebarOrder: (b + 1) * 1024,
      });
      for (let i = 0; i < d.lists.length; i++) {
        await ctx.db.insert("lists", { cid: listIds[i], wsId: a.wsId, boardId, name: d.lists[i], order: i, ...(d.wip && d.wip[0] === i ? { wipLimit: d.wip[1] } : {}) });
      }
    }
    // Personal stars for the two test logins.
    const priya = people.find((p) => p.name === "Priya Raman");
    const dana = people.find((p) => p.name === "Dana Fisk");
    const stars: [typeof priya, number[]][] = [[priya, [0, 1, 11]], [dana, [5, 6]]];
    for (const [p, boards] of stars) {
      if (!p) continue;
      for (let i = 0; i < boards.length; i++) await ctx.db.insert("boardStars", { wsId: a.wsId, userId: p.id as Id<"users">, boardId: "b_team_" + boards[i], order: (i + 1) * 1024 });
    }
    return null;
  },
});

/* How each track record finishes work: chance of finishing on time, and of leaving past-due work open. */
const RECORD: Record<Profile, { onTime: number; leaveOpen: number; over: [number, number] }> = {
  G: { onTime: 0.97, leaveOpen: 0, over: [0.7, 1.05] },
  T: { onTime: 0.8, leaveOpen: 0.07, over: [0.85, 1.3] },
  S: { onTime: 0.42, leaveOpen: 0.35, over: [1.1, 1.9] },
  N: { onTime: 0.9, leaveOpen: 0, over: [0.9, 1.3] },
};

/** One board's year of work. Returns the next task number. */
export const seedBoardTasks = internalMutation({
  args: { wsId: v.string(), board: v.number(), seqStart: v.number(), count: v.number() },
  returns: v.number(),
  handler: async (ctx, a) => {
    guard();
    const now = Date.now();
    const today = iso(now);
    const r = rng(900 + a.board * 31);
    const pick = <T,>(xs: T[]) => xs[Math.floor(r() * xs.length)];
    const d = BOARDS[a.board];
    const boardId = "b_team_" + a.board;
    const listIds = d.lists.map((_, i) => "l_team_" + a.board + "_" + i);
    const last = listIds.length - 1;
    const people = await peopleOf(ctx, a.wsId);
    const crew = people.filter((p) => d.crew.includes(p.dept as Dept) && p.profile !== "N");
    // New people work only on their own department's boards: about three tasks each in all.
    const fresh = people.filter((p) => p.dept === d.crew[0] && p.profile === "N");
    const homeBoards = BOARDS.filter((x) => x.crew[0] === d.crew[0]).length;
    const newcomerTasks = fresh.flatMap((p) => Array(Math.max(1, Math.round(3 / homeBoards))).fill(p));
    if (!crew.length) return a.seqStart;
    const firstOf = (id: string) => (people.find((p) => p.id === id)?.name || "").split(" ")[0];
    let seq = a.seqStart;
    const openIds: string[] = [];
    for (let k = 0; k < a.count; k++) {
      // A third of the work is recent (the last 40 days); the rest spreads back over the year,
      // thinning out with age, like a team that has grown.
      const recent = k < a.count * 0.4;
      const age = recent ? r() * 40 : 40 + 325 * Math.pow(r(), 1.5);
      const createdAt = now - Math.floor(age * DAY) - Math.floor(r() * 8 * 3600e3);
      // Recent work goes round the crew in turn, so everyone has enough to be judged on; new
      // people get their few tasks first.
      const newcomer = recent && k < newcomerTasks.length ? newcomerTasks[k] : null;
      const lead = newcomer || (recent ? crew[(k + a.board) % crew.length] : pick(crew));
      const rec = RECORD[lead.profile as Profile];
      const assigneeIds = r() < 0.05 && !newcomer ? [] : [lead.id].concat(!newcomer && r() < 0.12 ? [pick(crew).id] : []).filter((x, i, xs) => xs.indexOf(x) === i);
      const hasDue = r() < 0.88;
      const dueMs = createdAt + Math.floor((2 + r() * 18) * DAY);
      const dueDate = hasDue ? iso(dueMs) : null;
      const pastDue = hasDue && dueDate! < today;
      let done: boolean;
      let completedAt: number | null = null;
      if (!hasDue) done = age > 21 ? r() < 0.85 : r() < 0.3;
      // Work from months ago got finished, except by people who struggle to keep up.
      else if (pastDue) done = r() >= (age > 50 ? (lead.profile === "S" ? 0.12 : 0) : rec.leaveOpen);
      else done = r() < 0.18;
      if (done) {
        const late = hasDue && r() > rec.onTime;
        const span = hasDue ? (late ? dueMs - createdAt + (1 + r() * 8) * DAY : (dueMs - createdAt) * (0.3 + r() * 0.7)) : (1 + r() * 10) * DAY;
        completedAt = Math.min(now - 3600e3, createdAt + Math.floor(span));
      }
      // Open work sits in a middle stage; some has waited in review for a while.
      const stage = done ? last : r() < 0.35 ? 0 : d.review && r() < 0.3 ? d.review : 1 + Math.floor(r() * Math.max(1, last - 1));
      const startedAt = stage > 0 ? createdAt + Math.floor((0.2 + r() * 2) * DAY) : null;
      const priority = ["urgent", "high", "high", "medium", "medium", "medium", "low", "none"][Math.floor(r() * 8)];
      const title = pick(d.verbs) + " " + pick(d.things);
      seq++;
      const cid = "t_team_" + a.board + "_" + k;
      const estimate = r() < 0.42 ? [60, 90, 120, 180, 240, 360, 480][Math.floor(r() * 7)] : null;
      const timeLogs: { id: string; userId: string; minutes: number; at: number }[] = [];
      if (estimate && assigneeIds.length && (done || stage > 0)) {
        const total = Math.round(estimate * (rec.over[0] + r() * (rec.over[1] - rec.over[0])) * (done ? 1 : 0.5));
        const parts = 1 + Math.floor(r() * 3);
        const end = completedAt || now - 3600e3;
        for (let i = 0; i < parts; i++) timeLogs.push({ id: "tl_" + cid + "_" + i, userId: assigneeIds[0], minutes: Math.max(15, Math.round(total / parts / 15) * 15), at: Math.min(end, (startedAt || createdAt) + Math.floor(((i + 1) / (parts + 1)) * (end - (startedAt || createdAt)))) });
      }
      const checklists = r() < 0.12 ? [{ id: "cl_" + cid, title: "Checklist", items: ["Agree the scope", "First draft", "Review", "Hand off"].map((text, i) => ({ id: "ci_" + cid + "_" + i, text, done: done || i < Math.floor(r() * 3) })) }] : [];
      const labelIds = r() < 0.6 ? [("lb_team_" + a.board + "_" + Math.floor(r() * d.labels.length))] : [];
      const task = {
        cid, wsId: a.wsId, boardId, listId: listIds[stage], order: k, key: "TSK-" + seq, title, assigneeIds, priority, labelIds,
        dueDate, done, completedAt, checklists, attachments: [], followers: Array.from(new Set([lead.id].concat(assigneeIds))),
        createdAt, updatedAt: completedAt || Math.min(now - 3600e3, createdAt + Math.floor(r() * 6 * DAY)), createdBy: pick(crew).id, startedAt,
        ...(estimate ? { estimate } : {}), ...(timeLogs.length ? { timeLogs } : {}),
        ...(r() < 0.2 ? { description: pick(DESCRIPTIONS) } : {}),
        ...(dueDate && !done && r() < 0.5 ? { startDate: iso(Math.max(createdAt, dueMs - Math.floor((2 + r() * 6) * DAY))) } : {}),
      };
      await ctx.db.insert("tasks", { ...task, settledAt: settledAtOf(task) });
      if (!done) openIds.push(cid);
      const who = assigneeIds[0] || task.createdBy;
      // Never in the future: a task made an hour ago can't have been moved a day after.
      const act = (text: string, at: number, userId = who) => { const when = Math.min(at, now - 60e3); return ctx.db.insert("activity", { cid: "a_" + cid + "_" + Math.floor(when), wsId: a.wsId, boardId, taskId: cid, userId, text, at: when }); };
      await act("created this task", createdAt, task.createdBy);
      if (stage > 0 && !done) await act("moved this from " + d.lists[0] + " to " + d.lists[stage], startedAt || createdAt + 3600e3);
      if (done) await act("marked this complete", completedAt!);
      if (dueDate && r() < 0.1) await act("moved the due date to " + dueDate, createdAt + Math.floor(DAY));
      if (done && r() < 0.04) await act("reopened this task", completedAt! - 3600e3);
      // Conversation on about a quarter of tasks, some with @mentions (a few never answered).
      if (r() < 0.26) {
        const n = 1 + Math.floor(r() * 3);
        let at = createdAt + Math.floor(DAY * (0.3 + r()));
        for (let i = 0; i < n && at < now; i++) {
          const author = i === 0 ? who : pick(crew).id;
          const mention = r() < 0.3 ? pick(crew) : null;
          const body = mention && mention.id !== author ? "@" + mention.name.split(" ")[0] + " " + pick(ASKS) : pick(COMMENTS);
          await ctx.db.insert("comments", { cid: "c_" + cid + "_" + i, wsId: a.wsId, boardId, taskId: cid, authorId: author, body, createdAt: at });
          await act("commented on this task", at, author);
          // Most mentions get a reply from the person mentioned, a day or so later.
          if (mention && mention.id !== author && r() < 0.7 && at + DAY < now) {
            at += Math.floor(DAY * (0.2 + r()));
            await ctx.db.insert("comments", { cid: "c_" + cid + "_" + i + "_r", wsId: a.wsId, boardId, taskId: cid, authorId: mention.id, body: "On it, @" + firstOf(author) + ".", createdAt: at });
          }
          at += Math.floor(DAY * (0.5 + r() * 2));
        }
      }
      // Subtasks on a few tasks.
      if (r() < 0.06) {
        const subs = 2 + Math.floor(r() * 2);
        for (let i = 0; i < subs; i++) {
          seq++;
          const subDone = done || r() < 0.4;
          const sub = {
            cid: cid + "_s" + i, wsId: a.wsId, boardId, listId: task.listId, order: 1000 + k * 10 + i, key: "TSK-" + seq, title: ["Draft", "Review", "Finalise"][i] + ": " + title.toLowerCase(),
            assigneeIds: [i === 1 ? pick(crew).id : who], priority: "none", labelIds: [], dueDate: null, done: subDone,
            completedAt: subDone ? Math.min(now - 3600e3, (completedAt || now - DAY) - (subs - i) * 3600e3) : null,
            checklists: [], attachments: [], followers: [], createdAt: createdAt + 3600e3, updatedAt: createdAt + 7200e3, createdBy: who, parentId: cid, startedAt,
          };
          await ctx.db.insert("tasks", { ...sub, settledAt: settledAtOf(sub) });
        }
      }
    }
    // A few open tasks wait on others on the same board.
    for (let i = 0; i + 1 < openIds.length; i += 11) {
      const t = await ctx.db.query("tasks").withIndex("by_cid", (q) => q.eq("cid", openIds[i])).unique();
      if (t) await ctx.db.patch(t._id, { blockedBy: [openIds[i + 1]] });
    }
    return seq;
  },
});

/** Task numbering, and Priya's and Dana's inboxes. */
export const finish = internalMutation({
  args: { wsId: v.string(), taskSeq: v.number() },
  returns: v.null(),
  handler: async (ctx, a) => {
    guard();
    const ws = await ctx.db.query("workspaces").withIndex("by_cid", (q) => q.eq("cid", a.wsId)).unique();
    if (ws) await setTaskSeq(ctx, ws, a.taskSeq);
    const people = await peopleOf(ctx, a.wsId);
    const now = Date.now();
    const r = rng(4242);
    const tasks = (await ctx.db.query("tasks").withIndex("by_ws_and_settledAt", (q) => q.eq("wsId", a.wsId).eq("settledAt", undefined)).take(400))
      .concat(await ctx.db.query("tasks").withIndex("by_ws", (q) => q.eq("wsId", a.wsId)).order("desc").take(400));
    for (const login of ["Priya Raman", "Dana Fisk"]) {
      const me = people.find((p) => p.name === login);
      if (!me) continue;
      const others = people.filter((p) => p.id !== me.id);
      for (let i = 0; i < 24; i++) {
        const t = tasks[Math.floor(r() * tasks.length)];
        const kind = ["mention", "assigned", "comment"][i % 3];
        const actor = others[Math.floor(r() * others.length)];
        const at = now - Math.floor(i * 0.4 * DAY + r() * 3600e3);
        await ctx.db.insert("notifications", {
          cid: "n_team_" + me.id.slice(-6) + "_" + i, userId: me.id as Id<"users">, wsId: a.wsId, kind, taskId: t.cid, boardId: t.boardId, actorId: actor.id,
          text: kind === "mention" ? "mentioned you on" : kind === "assigned" ? "assigned you to" : "commented on", at, read: i > 5,
        });
        // The comment behind a comment or mention, so the Inbox can show what was said.
        if (kind !== "assigned") await ctx.db.insert("comments", { cid: "c_inbox_" + me.id.slice(-6) + "_" + i, wsId: a.wsId, boardId: t.boardId, taskId: t.cid, authorId: actor.id, createdAt: at, body: kind === "mention" ? "@" + me.name.split(" ")[0] + " " + ASKS[i % ASKS.length] : COMMENTS[i % COMMENTS.length] });
      }
    }
    return null;
  },
});

/** For a workspace seeded before inbox comments existed: adds the comment behind each seeded comment or mention notification. */
export const addInboxComments = internalMutation({
  args: { wsId: v.string() },
  handler: async (ctx, a) => {
    guard();
    const people = await peopleOf(ctx, a.wsId);
    let added = 0;
    for (const login of ["Priya Raman", "Dana Fisk"]) {
      const me = people.find((p) => p.name === login);
      if (!me) continue;
      const notes = await ctx.db.query("notifications").withIndex("by_user", (q) => q.eq("userId", me.id)).take(300);
      for (const n of notes) {
        if (!n.cid.startsWith("n_team_") || (n.kind !== "comment" && n.kind !== "mention") || !n.taskId || !n.actorId) continue;
        const i = Number(n.cid.split("_").pop());
        const cid = "c_inbox_" + me.id.slice(-6) + "_" + i;
        if (await ctx.db.query("comments").withIndex("by_cid", (q) => q.eq("cid", cid)).unique()) continue;
        await ctx.db.insert("comments", { cid, wsId: a.wsId, boardId: n.boardId ?? "", taskId: n.taskId, authorId: n.actorId, createdAt: n.at, body: n.kind === "mention" ? "@" + me.name.split(" ")[0] + " " + ASKS[i % ASKS.length] : COMMENTS[i % COMMENTS.length] });
        added++;
      }
    }
    return added;
  },
});

/** Everything but the photos: people, boards, a year of tasks, inboxes. */
export const seedTeam = internalAction({
  args: { wsId: v.string() },
  returns: v.string(),
  handler: async (ctx, a) => {
    guard();
    const pause = () => new Promise((res) => setTimeout(res, 900));
    await ctx.runMutation(internal.devTeam.seedPeople, { wsId: a.wsId });
    await ctx.runMutation(internal.devTeam.seedBoards, { wsId: a.wsId });
    let seq = 0;
    for (let b = 0; b < BOARDS.length; b++) {
      seq = await ctx.runMutation(internal.devTeam.seedBoardTasks, { wsId: a.wsId, board: b, seqStart: seq, count: 135 });
      await pause();
    }
    await ctx.runMutation(internal.devTeam.finish, { wsId: a.wsId, taskSeq: seq });
    return a.wsId + ": " + ROSTER.length + " people, " + BOARDS.length + " boards, " + seq + " tasks";
  },
});
