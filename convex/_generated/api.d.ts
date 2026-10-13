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
import type * as app from "../app.js";
import type * as auth from "../auth.js";
import type * as crons from "../crons.js";
import type * as http from "../http.js";
import type * as jobs from "../jobs.js";
import type * as lib_random from "../lib/random.js";
import type * as lib_scheduler from "../lib/scheduler.js";
import type * as lib_time from "../lib/time.js";
import type * as lib_totp from "../lib/totp.js";
import type * as lib_viewer from "../lib/viewer.js";
import type * as sync from "../sync.js";

import type {
  ApiFromModules,
  FilterApi,
  FunctionReference,
} from "convex/server";

declare const fullApi: ApiFromModules<{
  account: typeof account;
  app: typeof app;
  auth: typeof auth;
  crons: typeof crons;
  http: typeof http;
  jobs: typeof jobs;
  "lib/random": typeof lib_random;
  "lib/scheduler": typeof lib_scheduler;
  "lib/time": typeof lib_time;
  "lib/totp": typeof lib_totp;
  "lib/viewer": typeof lib_viewer;
  sync: typeof sync;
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

export declare const components: {};
