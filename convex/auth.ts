import { convexAuth } from "@convex-dev/auth/server";
import { Password } from "@convex-dev/auth/providers/Password";
import { Email } from "@convex-dev/auth/providers/Email";
import Google from "@auth/core/providers/google";
import Apple from "@auth/core/providers/apple";
import { customFetch } from "@auth/core";
import { ConvexCredentials } from "@convex-dev/auth/providers/ConvexCredentials";
import { createAccount } from "@convex-dev/auth/server";
import type { MutationCtx } from "./_generated/server";
import type { Id } from "./_generated/dataModel";
import { ConvexError } from "convex/values";
import { sendEmail, type EmailLogCtx } from "./lib/email";
import { resetCodeEmail } from "./lib/emailTemplates";
import { issueVerification } from "./emails";
import { getFlags } from "./lib/settings";
import { sha256Hex } from "./lib/random";
import { components, internal } from "./_generated/api";
import { revokeAllTokens, revokeLinkedDevices } from "./devices";
import { endAllSessions } from "./lib/accountDeletion";
import { APPLE_ISSUER, appleClientSecret, appleEmailVerified, verifyAppleIdentityToken } from "./lib/apple";

const RESET_MINUTES = 15;

/** "Forgot password": an 8-digit code by email; the reset-verification flow signs other sessions out,
    and createOrUpdateUser below disconnects the linked devices (everything, if the email was never confirmed). */
const PasswordReset = Email({
  id: "password-reset",
  maxAge: RESET_MINUTES * 60,
  async generateVerificationToken() {
    const bytes = new Uint32Array(1);
    crypto.getRandomValues(bytes);
    return String(bytes[0] % 100_000_000).padStart(8, "0");
  },
  // Convex Auth passes its action context as a second argument (untyped), used for the email log.
  async sendVerificationRequest({ identifier, token }, ...rest: unknown[]) {
    const ctx = rest[0] as EmailLogCtx | undefined;
    const res = await sendEmail({ to: identifier, ...resetCodeEmail({ code: token, minutes: RESET_MINUTES }), tags: { kind: "reset" } }, ctx?.runMutation ? ctx : undefined);
    if (!res.ok) throw new ConvexError("We couldn't send the reset email. Try again in a minute.");
  },
});

const AVATAR_TINTS = ["orange", "teal", "lavender", "amber", "blue", "pink"];

type Ctx = MutationCtx;
type UserId = Id<"users">;

/** A brand-new person: sign-ups must be open; they start onboarding, and (unless their email is
    already confirmed, as with Google) get the confirm-your-email message. */
async function setUpNewUser(ctx: Ctx, userId: UserId, verified: boolean) {
  if (!(await getFlags(ctx as never)).signups) throw new ConvexError("New sign-ups are paused for a little while. Please try again later.");
  const user = await ctx.db.get(userId);
  if (!user) return;
  // New people start the four-step onboarding (profile, workspace, invites, first board).
  await ctx.db.patch(userId, {
    color: AVATAR_TINTS[Math.floor(Math.random() * AVATAR_TINTS.length)],
    onboarding: { step: 1 },
    prefs: { sidebarCollapsed: false, notify: { assigned: true, mentions: true, comments: true, deadlines: true } },
    currentWorkspaceId: null,
  });
  if (!verified) await issueVerification(ctx as never, userId);
}

/**
 * Ends every way in that the person who signed up had, for when Google, Apple or a password reset
 * code is the first proof of who owns the address: how they sign in, sessions, linked devices, API tokens, AI agents,
 * browser notifications, the calendar feed link, and two-step verification (their authenticator
 * would lock the owner out). Everything, not the first few hundred: what is left over still works.
 * A reset keeps the password sign-in for `resetEmail`, which is about to get its new password.
 */
async function endEarlierAccess(ctx: Ctx, userId: UserId, resetEmail?: string) {
  for await (const a of ctx.db.query("authAccounts").withIndex("userIdAndProvider", (q) => q.eq("userId", userId))) {
    if (!(resetEmail && a.provider === "password" && a.providerAccountId === resetEmail)) await ctx.db.delete(a._id);
  }
  // Tokens too: a linked device trades its token for a new session, and API tokens need none.
  await revokeAllTokens(ctx, userId);
  for (;;) {
    // The MCP component lists up to 200 at a time.
    const grants = await ctx.runQuery(components.mcp.grants.list, { userId });
    if (!grants.length) break;
    for (const g of grants) await ctx.runMutation(components.mcp.grants.revoke, { userId, grantId: g._id });
  }
  for await (const p of ctx.db.query("pushSubscriptions").withIndex("by_user", (q) => q.eq("userId", userId))) await ctx.db.delete(p._id);
  for await (const row of ctx.db.query("userSecrets").withIndex("by_user", (q) => q.eq("userId", userId))) {
    await ctx.db.patch(row._id, { icalTokenHash: undefined, totpSecret: undefined, totpPendingSecret: undefined, totpEnabledAt: undefined, backupCodes: [] });
  }
  await endAllSessions(ctx, userId);
}

/**
 * Sign in with Google or Apple. An account whose email the provider has confirmed joins the Taskeni
 * account with that email. If that account's email was never confirmed (someone could have signed
 * up with an address they don't own), the provider's confirmation wins: the email is marked
 * confirmed and everything the earlier person could get in with ends, their password included (the
 * owner can set one with "Forgot password"). Apple's "Hide My Email" addresses are their own accounts.
 */
async function upsertOAuthUser(ctx: Ctx, existingUserId: UserId | null, profile: Record<string, unknown>, providerName: string): Promise<UserId> {
  const email = String(profile.email ?? "").trim().toLowerCase();
  const verified = profile.emailVerified === true;
  const name = typeof profile.name === "string" ? profile.name.trim() : "";
  const image = typeof profile.image === "string" ? profile.image : undefined;
  if (existingUserId) {
    const user = await ctx.db.get(existingUserId);
    if (user && verified && !user.emailVerificationTime) await ctx.db.patch(existingUserId, { emailVerificationTime: Date.now() });
    return existingUserId;
  }
  if (!email) throw new ConvexError(`Your ${providerName} account didn't share an email address, so Taskeni can't sign you in with it.`);
  if (verified) {
    const matches = (await ctx.db.query("users").withIndex("email", (q) => q.eq("email", email)).take(5)).filter((u) => !u.deleted);
    const match = matches.find((u) => u.emailVerificationTime) ?? matches[0];
    if (match) {
      if (!match.emailVerificationTime) await endEarlierAccess(ctx, match._id);
      await ctx.db.patch(match._id, {
        ...(match.emailVerificationTime ? {} : { emailVerificationTime: Date.now() }),
        ...(!match.name && name ? { name } : {}),
        ...(!match.image && image ? { image } : {}),
      });
      return match._id as UserId;
    }
  }
  const userId = (await ctx.db.insert("users", {
    email,
    ...(name ? { name } : {}),
    ...(image ? { image } : {}),
    ...(verified ? { emailVerificationTime: Date.now() } : {}),
  })) as UserId;
  await setUpNewUser(ctx, userId, verified);
  return userId;
}

/** Convex Auth's own create-or-update logic, kept for the password and email-code providers. */
async function upsertDefault(ctx: Ctx, args: { existingUserId: UserId | null; provider: { type: string }; profile: Record<string, unknown>; shouldLink?: boolean }): Promise<UserId> {
  const { emailVerified: profileEmailVerified, phoneVerified: profilePhoneVerified, ...profile } = args.profile;
  const emailVerified = profileEmailVerified === true;
  const phoneVerified = profilePhoneVerified === true;
  const shouldLinkViaEmail = args.shouldLink || emailVerified || args.provider.type === "email";
  let userId = args.existingUserId;
  if (userId === null && typeof profile.email === "string" && shouldLinkViaEmail) {
    const email = profile.email;
    const verifiedUsers = await ctx.db.query("users").withIndex("email", (q) => q.eq("email", email)).filter((q) => q.neq(q.field("emailVerificationTime"), undefined)).take(2);
    userId = verifiedUsers.length === 1 ? (verifiedUsers[0]._id as UserId) : null;
  }
  const data = { ...(emailVerified ? { emailVerificationTime: Date.now() } : null), ...(phoneVerified ? { phoneVerificationTime: Date.now() } : null), ...profile };
  const isNew = userId === null;
  if (userId !== null) await ctx.db.patch(userId, data);
  else userId = (await ctx.db.insert("users", data)) as UserId;
  if (isNew && args.existingUserId === null) await setUpNewUser(ctx, userId, emailVerified);
  return userId;
}

/**
 * Sign in with Apple on the website and the Mac app (AUTH_APPLE_ID is the Services ID). Apple's
 * client secret is a JWT that expires, so the token request is signed as it goes out (Apple's own
 * fetch, which patches its discovery document, does the rest).
 */
function apple() {
  const provider = Apple({
    clientSecret: "signed for each token request",
    profile(p) {
      const n = (p as { user?: { name?: { firstName?: string; lastName?: string } } }).user?.name;
      const name = [n?.firstName, n?.lastName].filter(Boolean).join(" ").trim();
      return {
        id: p.sub,
        ...(name ? { name } : {}),
        email: String(p.email ?? "").trim().toLowerCase(),
        emailVerified: appleEmailVerified(p.email_verified),
      };
    },
  });
  const fetches = provider as unknown as Record<symbol, typeof fetch>;
  const appleFetch = fetches[customFetch];
  fetches[customFetch] = async (input, init) => {
    const url = new URL(input instanceof Request ? input.url : String(input));
    if (url.origin === APPLE_ISSUER && url.pathname === "/auth/token" && init?.body) {
      const body = new URLSearchParams(init.body as URLSearchParams | string);
      body.set("client_secret", await appleClientSecret());
      return appleFetch(input, { ...init, body });
    }
    return appleFetch(input, init);
  };
  return provider;
}

export const { auth, signIn, signOut, store, isAuthenticated } = convexAuth({
  providers: [
    // Sign in with Google (AUTH_GOOGLE_ID / AUTH_GOOGLE_SECRET on the deployment). Only the basic
    // scopes: name, email (and whether Google has confirmed it) and picture.
    Google({
      profile(p) {
        return {
          id: p.sub,
          name: p.name,
          email: String(p.email ?? "").trim().toLowerCase(),
          image: p.picture,
          emailVerified: p.email_verified === true,
        };
      },
    }),
    apple(),
    // Sign in with Apple from the iPhone/iPad app's native sheet: the page sends the identity token
    // Apple gave the app (and the nonce it was bound to); the account is the same "apple" one.
    ConvexCredentials({
      id: "apple-native",
      authorize: async (params, ctx) => {
        const claims = await verifyAppleIdentityToken(String(params.identityToken ?? ""), String(params.nonce ?? ""));
        // Apple only shares the name the first time, with the app, not in the token.
        const name = String(params.name ?? "").trim().slice(0, 120);
        const { user } = await createAccount(ctx, {
          provider: "apple",
          account: { id: claims.sub },
          profile: { email: String(claims.email ?? "").trim().toLowerCase(), emailVerified: appleEmailVerified(claims.email_verified), ...(name ? { name } : {}) },
        });
        return { userId: user._id };
      },
    }),
    // The iPhone/iPad/Mac apps: their device token (from linking) opens an ordinary session, so
    // the apps can call the same functions as the web app (convex/devices.ts).
    ConvexCredentials({
      id: "device",
      authorize: async (params, ctx) => {
        const token = String(params.token ?? "");
        if (!/^tk_[A-Za-z0-9_-]{20,}$/.test(token)) return null;
        const userId = await ctx.runMutation(internal.devices.userForDeviceToken, { hash: await sha256Hex(token) });
        return userId ? { userId } : null;
      },
    }),
    Password({
      profile(params) {
        const email = String(params.email ?? "").trim().toLowerCase();
        if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email)) {
          throw new ConvexError("Enter a valid email address.");
        }
        const name = typeof params.name === "string" ? params.name.trim() : "";
        return {
          email,
          ...(name ? { name } : {}),
        };
      },
      validatePasswordRequirements(password: string) {
        // Same rule the sign-up form shows: 8+ characters with at least one letter and one number.
        if (password.length < 8 || !/[A-Za-z]/.test(password) || !/\d/.test(password)) {
          throw new ConvexError("Use 8 or more characters, with at least one letter and one number.");
        }
      },
      reset: PasswordReset,
    }),
  ],
  callbacks: {
    // Suspended accounts (admin panel) can't start a session.
    async beforeSessionCreation(ctx, { userId }) {
      const user = await ctx.db.get(userId);
      if (user && (user as { suspendedAt?: number }).suspendedAt) throw new ConvexError("This account is suspended. Email support@taskeni.app if you think that's a mistake.");
    },
    async createOrUpdateUser(ctx, args) {
      // Convex Auth types ctx loosely; it is this app's mutation context.
      const c = ctx as unknown as Ctx;
      const existing = args.existingUserId as UserId | null;
      if (args.provider.id === "google") return upsertOAuthUser(c, existing, args.profile, "Google");
      if (args.provider.id === "apple") return upsertOAuthUser(c, existing, args.profile, "Apple");
      // The only codes Convex Auth checks here are password resets. The linked devices go when the
      // code is accepted, just before the library ends the old sessions. If the email was never
      // confirmed, somebody else may have signed up with it: all they set up goes too.
      if (existing && args.type === "verification" && args.provider.id === "password") {
        const user = await c.db.get(existing);
        const email = typeof args.profile.email === "string" ? args.profile.email : undefined;
        if (user && !user.emailVerificationTime && email) await endEarlierAccess(c, existing, email);
        else await revokeLinkedDevices(c, existing);
      }
      return upsertDefault(c, { ...args, existingUserId: existing });
    },
  },
});
