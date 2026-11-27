import type { FeaturePage } from "../types";
import views from "./views";
import tasks from "./tasks";
import builtIn from "./built-in";
import timeTracking from "./time-tracking";
import planning from "./planning";
import automations from "./automations";
import ai from "./ai";
import reports from "./reports";
import clientSharing from "./client-sharing";
import integrations from "./integrations";
import mcp from "./mcp";
import notifications from "./notifications";
import apps from "./apps";
import teamMonitoring from "./team-monitoring";

/** Feature pages in menu order: everyday work first, then planning, then what connects outward. */
export const FEATURES: FeaturePage[] = [
  views,
  tasks,
  builtIn,
  timeTracking,
  teamMonitoring,
  planning,
  automations,
  ai,
  reports,
  clientSharing,
  integrations,
  mcp,
  notifications,
  apps,
];
