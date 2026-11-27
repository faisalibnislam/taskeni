import type { HelpCategory } from "../types";

/** Help center categories, in display order. Articles live in ./<slug>/*.md. */
export const HELP_CATEGORIES: HelpCategory[] = [
  {
    slug: "getting-started",
    title: "Getting started",
    description: "Create your Taskeni account, set up your first board, import from Trello or a CSV file, install the apps, and learn the keyboard shortcuts.",
    icon: "house",
  },
  {
    slug: "boards-and-views",
    title: "Boards and views",
    description: "Set up boards in Taskeni: lists and the completion list, labels and filters, custom fields, task templates, automations, and the five views.",
    icon: "columns-3",
  },
  {
    slug: "tasks",
    title: "Tasks",
    description: "Work with tasks in Taskeni: quick add syntax, task details, subtasks and dependencies, comments, mentions, files, and bulk actions on many tasks.",
    icon: "circle-check",
  },
  {
    slug: "planning-and-time",
    title: "Planning and time",
    description: "Plan your time in Taskeni with recurring tasks, reminders, time tracking and estimates, My tasks, Home, team workload, and a calendar feed.",
    icon: "calendar",
  },
  {
    slug: "team-and-permissions",
    title: "Team and permissions",
    description: "Invite people to Taskeni, understand what owners, admins, members and guests can do, keep boards private, and manage or leave workspaces.",
    icon: "users",
  },
  {
    slug: "notifications",
    title: "Notifications",
    description: "Choose what Taskeni tells you about and where: the notifications inbox, desktop and push notifications, email settings, and the daily digest.",
    icon: "bell",
  },
  {
    slug: "ai",
    title: "Keni AI",
    description: "Use optional Keni AI in Taskeni to catch up on tasks, ask about your work and search by meaning, and see how credits work and what data is sent.",
    icon: "keni-ai",
  },
  {
    slug: "integrations",
    title: "Integrations and API",
    description: "Connect Taskeni to Slack and GitHub, turn emails and request forms into tasks, send webhooks, use the REST API, and link AI assistants with MCP.",
    icon: "link",
  },
  {
    slug: "reports-and-sharing",
    title: "Reports and sharing",
    description: "See cycle time, throughput and overdue trends in Taskeni reports, share read-only boards with clients, and copy links or AI briefs of tasks.",
    icon: "eye",
  },
  {
    slug: "account-and-security",
    title: "Account and security",
    description: "Protect your Taskeni account with two-step verification, manage sessions and passwords, restore from Trash, export your data, or delete your account.",
    icon: "lock",
  },
  {
    slug: "plans-and-billing",
    title: "Plans and billing",
    description: "Compare Taskeni's Free, Pro and Business plans, see how members and guests are counted, upgrade or cancel, and buy extra Keni AI credits.",
    icon: "star",
  },
];
