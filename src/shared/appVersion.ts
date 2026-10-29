import { validateVersion } from "./version";

/**
 * The version this build was made from: VERSION, read and checked at build time (next.config.ts),
 * so every screen shows the same number. The rules are in ./version.ts.
 */
export function getCurrentVersion(): string {
  const version = process.env.NEXT_PUBLIC_TASKENI_VERSION;
  if (!validateVersion(version)) throw new Error(`The build has no valid version (got "${version ?? ""}").`);
  return version;
}
