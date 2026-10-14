import { convexAuth } from "@convex-dev/auth/server";
import { Password } from "@convex-dev/auth/providers/Password";
import { Email } from "@convex-dev/auth/providers/Email";
import { ConvexError } from "convex/values";
import { sendEmail } from "./lib/email";
import { resetCodeEmail } from "./lib/emailTemplates";
import { issueVerification } from "./emails";

const RESET_MINUTES = 15;

/** "Forgot password": an 8-digit code by email; the reset-verification flow signs other sessions out. */
const PasswordReset = Email({
  id: "password-reset",
  maxAge: RESET_MINUTES * 60,
  async generateVerificationToken() {
    const bytes = new Uint32Array(1);
    crypto.getRandomValues(bytes);
    return String(bytes[0] % 100_000_000).padStart(8, "0");
  },
  async sendVerificationRequest({ identifier, token }) {
    const res = await sendEmail({ to: identifier, ...resetCodeEmail({ code: token, minutes: RESET_MINUTES }), tags: { kind: "reset" } });
    if (!res.ok) throw new ConvexError("We couldn't send the reset email. Try again in a minute.");
  },
});

const AVATAR_TINTS = ["orange", "teal", "lavender", "amber", "blue", "pink"];

export const { auth, signIn, signOut, store, isAuthenticated } = convexAuth({
  providers: [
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
    async afterUserCreatedOrUpdated(ctx, { userId, existingUserId }) {
      if (existingUserId) return;
      const user = await ctx.db.get(userId);
      if (!user) return;
      // New people start the four-step onboarding (profile, workspace, invites, first board).
      await ctx.db.patch(userId, {
        color: AVATAR_TINTS[Math.floor(Math.random() * AVATAR_TINTS.length)],
        onboarding: { step: 1 },
        prefs: { sidebarCollapsed: false, notify: { assigned: true, mentions: true, comments: true, deadlines: true } },
        currentWorkspaceId: null,
      });
      // Confirm-your-email message; the app shows a banner until the link is used.
      await issueVerification(ctx as never, userId);
    },
  },
});
