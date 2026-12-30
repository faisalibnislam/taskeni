/* eslint-disable */
/**
 * Generated `api` utility.
 *
 * THIS CODE IS AUTOMATICALLY GENERATED.
 *
 * To regenerate, run `npx convex dev`.
 * @module
 */

import type * as account from "../account.js";
import type * as admin_catalog from "../admin/catalog.js";
import type * as admin_core from "../admin/core.js";
import type * as admin_metrics from "../admin/metrics.js";
import type * as admin_ops from "../admin/ops.js";
import type * as admin_polar from "../admin/polar.js";
import type * as admin_users from "../admin/users.js";
import type * as admin_workspaces from "../admin/workspaces.js";
import type * as agent from "../agent.js";
import type * as ai from "../ai.js";
import type * as app from "../app.js";
import type * as approvals from "../approvals.js";
import type * as assistant from "../assistant.js";
import type * as audit from "../audit.js";
import type * as auth from "../auth.js";
import type * as automations from "../automations.js";
import type * as billing from "../billing.js";
import type * as connectApps from "../connectApps.js";
import type * as crons from "../crons.js";
import type * as dataExport from "../dataExport.js";
import type * as devSeed from "../devSeed.js";
import type * as devTeam from "../devTeam.js";
import type * as devices from "../devices.js";
import type * as emails from "../emails.js";
import type * as forms from "../forms.js";
import type * as github from "../github.js";
import type * as http from "../http.js";
import type * as inbound from "../inbound.js";
import type * as inbox from "../inbox.js";
import type * as jobs from "../jobs.js";
import type * as lib_accountDeletion from "../lib/accountDeletion.js";
import type * as lib_admin from "../lib/admin.js";
import type * as lib_apple from "../lib/apple.js";
import type * as lib_approval from "../lib/approval.js";
import type * as lib_assistant from "../lib/assistant.js";
import type * as lib_assistantThreads from "../lib/assistantThreads.js";
import type * as lib_audit from "../lib/audit.js";
import type * as lib_automations from "../lib/automations.js";
import type * as lib_billing from "../lib/billing.js";
import type * as lib_catalog from "../lib/catalog.js";
import type * as lib_connectedApps from "../lib/connectedApps.js";
import type * as lib_email from "../lib/email.js";
import type * as lib_emailTemplates from "../lib/emailTemplates.js";
import type * as lib_embed from "../lib/embed.js";
import type * as lib_gemini from "../lib/gemini.js";
import type * as lib_inbox from "../lib/inbox.js";
import type * as lib_limits from "../lib/limits.js";
import type * as lib_notify from "../lib/notify.js";
import type * as lib_outbox from "../lib/outbox.js";
import type * as lib_placements from "../lib/placements.js";
import type * as lib_plan from "../lib/plan.js";
import type * as lib_polar from "../lib/polar.js";
import type * as lib_prefs from "../lib/prefs.js";
import type * as lib_random from "../lib/random.js";
import type * as lib_reads from "../lib/reads.js";
import type * as lib_scheduler from "../lib/scheduler.js";
import type * as lib_service from "../lib/service.js";
import type * as lib_settings from "../lib/settings.js";
import type * as lib_settled from "../lib/settled.js";
import type * as lib_site from "../lib/site.js";
import type * as lib_taskSeq from "../lib/taskSeq.js";
import type * as lib_time from "../lib/time.js";
import type * as lib_timeEntries from "../lib/timeEntries.js";
import type * as lib_totp from "../lib/totp.js";
import type * as lib_uploads from "../lib/uploads.js";
import type * as lib_viewer from "../lib/viewer.js";
import type * as lib_votes from "../lib/votes.js";
import type * as lib_webhookAccess from "../lib/webhookAccess.js";
import type * as mcp from "../mcp.js";
import type * as migrations from "../migrations.js";
import type * as mobile from "../mobile.js";
import type * as plans from "../plans.js";
import type * as platform from "../platform.js";
import type * as presence from "../presence.js";
import type * as pricing from "../pricing.js";
import type * as push from "../push.js";
import type * as pushNode from "../pushNode.js";
import type * as reports from "../reports.js";
import type * as rest from "../rest.js";
import type * as share from "../share.js";
import type * as slack from "../slack.js";
import type * as smartSearch from "../smartSearch.js";
import type * as support from "../support.js";
import type * as sync from "../sync.js";
import type * as team from "../team.js";
import type * as timeEntries from "../timeEntries.js";
import type * as votes from "../votes.js";
import type * as webhooks from "../webhooks.js";

import type {
  ApiFromModules,
  FilterApi,
  FunctionReference,
} from "convex/server";

declare const fullApi: ApiFromModules<{
  account: typeof account;
  "admin/catalog": typeof admin_catalog;
  "admin/core": typeof admin_core;
  "admin/metrics": typeof admin_metrics;
  "admin/ops": typeof admin_ops;
  "admin/polar": typeof admin_polar;
  "admin/users": typeof admin_users;
  "admin/workspaces": typeof admin_workspaces;
  agent: typeof agent;
  ai: typeof ai;
  app: typeof app;
  approvals: typeof approvals;
  assistant: typeof assistant;
  audit: typeof audit;
  auth: typeof auth;
  automations: typeof automations;
  billing: typeof billing;
  connectApps: typeof connectApps;
  crons: typeof crons;
  dataExport: typeof dataExport;
  devSeed: typeof devSeed;
  devTeam: typeof devTeam;
  devices: typeof devices;
  emails: typeof emails;
  forms: typeof forms;
  github: typeof github;
  http: typeof http;
  inbound: typeof inbound;
  inbox: typeof inbox;
  jobs: typeof jobs;
  "lib/accountDeletion": typeof lib_accountDeletion;
  "lib/admin": typeof lib_admin;
  "lib/apple": typeof lib_apple;
  "lib/approval": typeof lib_approval;
  "lib/assistant": typeof lib_assistant;
  "lib/assistantThreads": typeof lib_assistantThreads;
  "lib/audit": typeof lib_audit;
  "lib/automations": typeof lib_automations;
  "lib/billing": typeof lib_billing;
  "lib/catalog": typeof lib_catalog;
  "lib/connectedApps": typeof lib_connectedApps;
  "lib/email": typeof lib_email;
  "lib/emailTemplates": typeof lib_emailTemplates;
  "lib/embed": typeof lib_embed;
  "lib/gemini": typeof lib_gemini;
  "lib/inbox": typeof lib_inbox;
  "lib/limits": typeof lib_limits;
  "lib/notify": typeof lib_notify;
  "lib/outbox": typeof lib_outbox;
  "lib/placements": typeof lib_placements;
  "lib/plan": typeof lib_plan;
  "lib/polar": typeof lib_polar;
  "lib/prefs": typeof lib_prefs;
  "lib/random": typeof lib_random;
  "lib/reads": typeof lib_reads;
  "lib/scheduler": typeof lib_scheduler;
  "lib/service": typeof lib_service;
  "lib/settings": typeof lib_settings;
  "lib/settled": typeof lib_settled;
  "lib/site": typeof lib_site;
  "lib/taskSeq": typeof lib_taskSeq;
  "lib/time": typeof lib_time;
  "lib/timeEntries": typeof lib_timeEntries;
  "lib/totp": typeof lib_totp;
  "lib/uploads": typeof lib_uploads;
  "lib/viewer": typeof lib_viewer;
  "lib/votes": typeof lib_votes;
  "lib/webhookAccess": typeof lib_webhookAccess;
  mcp: typeof mcp;
  migrations: typeof migrations;
  mobile: typeof mobile;
  plans: typeof plans;
  platform: typeof platform;
  presence: typeof presence;
  pricing: typeof pricing;
  push: typeof push;
  pushNode: typeof pushNode;
  reports: typeof reports;
  rest: typeof rest;
  share: typeof share;
  slack: typeof slack;
  smartSearch: typeof smartSearch;
  support: typeof support;
  sync: typeof sync;
  team: typeof team;
  timeEntries: typeof timeEntries;
  votes: typeof votes;
  webhooks: typeof webhooks;
}>;

/**
 * A utility for referencing Convex functions in your app's public API.
 *
 * Usage:
 * ```js
 * const myFunctionReference = api.myModule.myFunction;
 * ```
 */
export declare const api: FilterApi<
  typeof fullApi,
  FunctionReference<any, "public">
>;

/**
 * A utility for referencing Convex functions in your app's internal API.
 *
 * Usage:
 * ```js
 * const myFunctionReference = internal.myModule.myFunction;
 * ```
 */
export declare const internal: FilterApi<
  typeof fullApi,
  FunctionReference<any, "internal">
>;

export declare const components: {
  mcp: import("@convex-dev/mcp/_generated/component.js").ComponentApi<"mcp">;
  rateLimiter: import("@convex-dev/rate-limiter/_generated/component.js").ComponentApi<"rateLimiter">;
  presence: import("@convex-dev/presence/_generated/component.js").ComponentApi<"presence">;
};
