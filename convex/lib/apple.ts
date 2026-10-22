import { createRemoteJWKSet, importPKCS8, jwtVerify, SignJWT, type JWTPayload } from "jose";
import { ConvexError } from "convex/values";
import { env } from "../_generated/server";

/*
 * Sign in with Apple. Two ways in, one account per Apple ID (provider "apple", keyed by Apple's
 * `sub`, which is the same for the website and the apps of one team):
 *   - website and Mac app: the usual OAuth redirect through the Services ID (AUTH_APPLE_ID). Apple
 *     wants its client secret as a short-lived JWT signed with the Sign in with Apple key, so one
 *     is made for each token request instead of storing one that expires every six months;
 *   - iPhone and iPad app: Apple's own sheet in the app, which hands the web page an identity token
 *     for the app's bundle id (AUTH_APPLE_BUNDLE_ID), checked here against Apple's public keys.
 */

export const APPLE_ISSUER = "https://appleid.apple.com";

function privateKeyPem(): string {
  const raw = env.AUTH_APPLE_PRIVATE_KEY ?? "";
  // The Convex CLI won't take a value starting with "-----", so the key is usually stored without
  // its BEGIN/END lines.
  return raw.includes("BEGIN") ? raw : `-----BEGIN PRIVATE KEY-----\n${raw}\n-----END PRIVATE KEY-----`;
}

/** The client secret for Apple's token endpoint, valid for a few minutes. */
export async function appleClientSecret(): Promise<string> {
  const clientId = env.AUTH_APPLE_ID;
  const teamId = env.AUTH_APPLE_TEAM_ID;
  const keyId = env.AUTH_APPLE_KEY_ID;
  if (!clientId || !teamId || !keyId || !env.AUTH_APPLE_PRIVATE_KEY) throw new Error("Sign in with Apple isn't configured on this deployment.");
  const key = await importPKCS8(privateKeyPem(), "ES256");
  return new SignJWT({})
    .setProtectedHeader({ alg: "ES256", kid: keyId })
    .setIssuer(teamId)
    .setSubject(clientId)
    .setAudience(APPLE_ISSUER)
    .setIssuedAt()
    .setExpirationTime("5m")
    .sign(key);
}

const appleKeys = createRemoteJWKSet(new URL(`${APPLE_ISSUER}/auth/keys`));

async function sha256Hex(text: string): Promise<string> {
  const digest = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(text));
  return Array.from(new Uint8Array(digest), (b) => b.toString(16).padStart(2, "0")).join("");
}

export type AppleClaims = JWTPayload & { sub: string; email?: string; email_verified?: boolean | string };

/**
 * An identity token from the iPhone/iPad app's Sign in with Apple sheet: signed by Apple, for our
 * app, unexpired, and bound to this sign-in (the page made the nonce; the app asked Apple to put
 * its SHA-256 in the token), so a token can't be replayed.
 */
export async function verifyAppleIdentityToken(identityToken: string, rawNonce: string): Promise<AppleClaims> {
  if (!identityToken || rawNonce.length < 16) throw new ConvexError("Sign in with Apple didn't finish. Try again.");
  let payload: JWTPayload;
  try {
    ({ payload } = await jwtVerify(identityToken, appleKeys, { issuer: APPLE_ISSUER, audience: env.AUTH_APPLE_BUNDLE_ID ?? "app.taskeni.ios" }));
  } catch {
    throw new ConvexError("Sign in with Apple didn't finish. Try again.");
  }
  if (typeof payload.sub !== "string" || payload.nonce !== (await sha256Hex(rawNonce))) {
    throw new ConvexError("Sign in with Apple didn't finish. Try again.");
  }
  return payload as AppleClaims;
}

export const appleEmailVerified = (v: unknown) => v === true || v === "true";
