import type { HelpCategory } from "../types";

/** Help center categories, in display order. Articles live in ./<slug>/*.md. */
export const HELP_CATEGORIES: HelpCategory[] = [
  {
    slug: "getting-started",
    title: "Getting started",
    description: "Create your account, set up your first board, and learn your way around.",
    icon: "house",
  },
  {
    slug: "boards-and-views",
    title: "Boards and views",
    description: "Lists, labels, filters, custom fields, templates, automations, and the five views.",
    icon: "columns-3",
  },
  {
    slug: "tasks",
    title: "Tasks",
    description: "Quick add, task details, subtasks, dependencies, comments, files, and bulk actions.",
    icon: "circle-check",
  },
  {
    slug: "planning-and-time",
    title: "Planning and time",
    description: "Recurring work, reminders, time tracking, My tasks, workload, and the calendar feed.",
    icon: "calendar",
  },
  {
    slug: "team-and-permissions",
    title: "Team and permissions",
    description: "Invitations, roles, guests, private boards, and managing workspaces.",
    icon: "users",
  },
  {
    slug: "notifications",
    title: "Notifications",
    description: "What you get told about, the inbox, desktop notifications, and email.",
    icon: "bell",
  },
  {
    slug: "ai",
    title: "Keni AI",
    description: "Optional Keni AI: catch-ups, asking about your work, search by meaning, credits, and what data is sent.",
    icon: "keni-ai",
  },
  {
    slug: "integrations",
    title: "Integrations and API",
    description: "Slack, GitHub, email to task, request forms, webhooks, the REST API, and MCP.",
    icon: "link",
  },
  {
    slug: "reports-and-sharing",
    title: "Reports and sharing",
    description: "Reports on cycle time and throughput, client share links, and task links.",
    icon: "eye",
  },
  {
    slug: "account-and-security",
    title: "Account and security",
    description: "Two-step verification, passwords, sessions, Trash, data export, and account deletion.",
    icon: "lock",
  },
  {
    slug: "plans-and-billing",
    title: "Plans and billing",
    description: "What each plan includes, member and guest limits, upgrading, and Keni AI credit packs.",
    icon: "star",
  },
];
