import { cronJobs } from "convex/server";
import { internal } from "./_generated/api";

const crons = cronJobs();

// Recurring work: keep a week of upcoming occurrences on every board.
crons.interval("materialize recurring series", { hours: 1 }, internal.jobs.runSchedules, {});

export default crons;
