import { cronJobs } from "convex/server";
import { internal } from "./_generated/api";

const crons = cronJobs();

// Recurring work: keep a week of upcoming occurrences on every board.
crons.interval("materialize recurring series", { hours: 1 }, internal.jobs.runSchedules, {});

// Daily digest emails go out at 8:00 in each person's time zone.
crons.cron("daily digest", "0 * * * *", internal.emails.planDigests, {});

// Team page: alerts for owners and admins (a board turns At risk, someone reaches High load), and
// the weekly owner digest on Monday at 8:00 in each workspace's time zone.
crons.cron("team alerts and weekly digest", "10 * * * *", internal.team.sweep, {});

// "Due date passed" automations.
crons.cron("due date automations", "5 * * * *", internal.automations.dueSweep, {});

// Smart search: embed tasks and comments changed since the last run (only workspaces with AI on).
crons.interval("embed changed tasks and comments", { minutes: 2 }, internal.smartSearch.processQueue, {});

// Trash older than 30 days, unreferenced files, and old webhook logs.
crons.cron("purge trash and files", "30 3 * * *", internal.platform.purge, {});
crons.cron("prune webhook deliveries", "45 3 * * *", internal.webhooks.pruneDeliveries, {});
crons.cron("prune task create keys", "40 3 * * *", internal.agent.pruneCreateKeys, {});

// Business plans: a backup of each workspace every night, kept 30 days (convex/dataExport.ts).
crons.cron("nightly backups", "20 2 * * *", internal.dataExport.planBackups, {});

// Business plans: a backup of each workspace every night, kept 30 days (convex/dataExport.ts).
crons.cron("nightly backups", "20 2 * * *", internal.dataExport.planBackups, {});

// Billing safety net: re-read paying workspaces' subscriptions from Polar in case a webhook was missed.
crons.cron("reconcile billing", "15 4 * * *", internal.billing.reconcile, {});

// Workspace audit logs keep a year.
crons.cron("prune audit log", "55 3 * * *", internal.audit.prune, {});

// The admin email log keeps 90 days.
crons.cron("prune email log", "50 3 * * *", internal.admin.ops.pruneEmailLog, {});

export default crons;
