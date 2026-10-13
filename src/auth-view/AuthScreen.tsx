"use client";

/*
 * Sign in, sign up, two-step verification, and invite links — the Taskeni Auth design
 * (design-reference/Taskeni Auth.dc.html) on Convex Auth. The markup is the generated
 * AuthView; this component builds the view model it renders.
 */
import { useAuthActions } from "@convex-dev/auth/react";
import { useConvexAuth, useMutation, useQuery } from "convex/react";
import { ConvexError } from "convex/values";
import { useRouter } from "next/navigation";
import { useEffect, useMemo, useRef, useState, type FormEvent } from "react";
import { api } from "../../convex/_generated/api";
import AuthView from "./generated/AuthView";

type Step = "signin" | "signup" | "forgot" | "twofa";

const EMAIL_RE = /^[^\s@]+@[^\s@]+\.[^\s@]+$/;
const strongEnough = (pw: string) => pw.length >= 8 && /[a-z]/i.test(pw) && /\d/.test(pw);

function messageFor(err: unknown, step: Step): string {
  if (err instanceof ConvexError && typeof err.data === "string") return err.data;
  const raw = err instanceof Error ? err.message : String(err);
  if (/InvalidSecret|InvalidAccountId|Invalid credentials/i.test(raw)) {
    return "That email and password don't match. Try again or reset your password.";
  }
  if (/already exists/i.test(raw)) return "An account already uses that email. Sign in instead.";
  if (/TooManyFailedAttempts|rate/i.test(raw)) return "Too many attempts. Wait a few minutes, then try again.";
  if (step === "twofa") return "That code didn't work. Codes change every 30 seconds, so enter the newest one.";
  return "Couldn't complete that. Check your connection and try again.";
}

export default function AuthScreen({ initialStep = "signin", inviteToken }: { initialStep?: Step; inviteToken?: string }) {
  const router = useRouter();
  const { signIn, signOut } = useAuthActions();
  const { isAuthenticated, isLoading } = useConvexAuth();
  const boot = useQuery(api.app.bootstrap, isAuthenticated ? {} : "skip");
  const invite = useQuery(api.account.invitationPreview, inviteToken ? { token: inviteToken } : "skip");
  const verifySecondStep = useMutation(api.account.verifySecondStep);
  const acceptInvitation = useMutation(api.account.acceptInvitation);

  const [chosenStep, setStep] = useState<Step>(initialStep);
  const [form, setForm] = useState({ auName: "", auEmail: "", auPw: "", auCode: "", auTerms: false });
  const [error, setError] = useState("");
  const [notice, setNotice] = useState("");
  const [busy, setBusy] = useState(false);
  // Guards against accepting the same invite twice while the first request is in flight.
  const accepting = useRef(false);

  const inviteOk = !!invite && invite.status === "pending";
  // A signed-in session that still owes its second step always shows the code screen.
  const step: Step = boot && boot.signedIn && boot.mfaRequired ? "twofa" : chosenStep;
  // The invited address fills in until the person types their own.
  const emailValue = form.auEmail || invite?.email || "";
  const inviteError = invite && invite.status !== "pending" ? "That invitation is no longer valid. Ask the workspace owner to send a new one." : "";

  // Once signed in: the second step if the account has one, then the invite, then the app.
  useEffect(() => {
    if (!isAuthenticated || !boot || !boot.signedIn || boot.mfaRequired) return;
    if (inviteToken && inviteOk && !accepting.current) {
      accepting.current = true;
      acceptInvitation({ token: inviteToken })
        .then(() => router.replace("/home"))
        .catch((e) => { setError(messageFor(e, "signin")); accepting.current = false; });
      return;
    }
    if (!inviteToken || (invite !== undefined && !inviteOk)) router.replace("/home");
  }, [isAuthenticated, boot, inviteToken, inviteOk, invite, acceptInvitation, router]);

  const v = useMemo(() => {
    const set = (key: keyof typeof form) => (e: { target: { value: string } }) => {
      setForm((f) => ({ ...f, [key]: e.target.value }));
      setError("");
    };
    // Autocomplete hints let password managers and one-time-code autofill do their job.
    const AUTOCOMPLETE: Record<string, string> = {
      auName: "name",
      auEmail: "email",
      auPw: step === "signup" ? "new-password" : "current-password",
      auCode: "one-time-code",
    };
    const F = (key: keyof typeof form, label: string, type: string, placeholder: string, hint = "") => ({
      key, label, type, placeholder, hint, value: key === "auEmail" ? emailValue : String(form[key] || ""), onChange: set(key),
      autoComplete: AUTOCOMPLETE[key], inputMode: key === "auCode" ? "text" : undefined,
    });
    const go = (s: Step) => { setStep(s); setError(""); setNotice(""); };
    const wsName = inviteOk ? invite!.workspaceName : null;
    const V: Record<Step, Record<string, unknown>> = {
      signin: {
        title: wsName ? "Sign in to join " + wsName : "Sign in to Taskeni",
        subtitle: wsName ? "You already have a Taskeni account. Sign in to accept the invitation." : "Welcome back. Pick up where your team left off.",
        fields: [F("auEmail", "Email", "email", "you@company.com"), F("auPw", "Password", "password", "Your password")],
        showForgot: true,
        submitLabel: busy ? "Signing in…" : "Sign in",
        altText: "New to Taskeni?", altLabel: "Create an account", onAlt: () => go("signup"),
      },
      signup: {
        title: wsName ? "Join " + wsName : "Create your account",
        subtitle: wsName ? "You were invited to this workspace on Taskeni. Create your account to join." : "Set up your workspace in about a minute.",
        fields: [
          F("auName", "Full name", "text", "Alex Morgan"),
          F("auEmail", "Work email", "email", "you@company.com"),
          F("auPw", "Password", "password", "At least 8 characters", "Use 8 or more characters, with at least one letter and one number."),
        ],
        showTerms: true,
        submitLabel: busy ? "Creating account…" : "Create account",
        altText: "Already have an account?", altLabel: "Sign in", onAlt: () => go("signin"),
      },
      forgot: {
        title: "Reset your password",
        subtitle: "Password reset by email isn't switched on for this Taskeni yet. Ask your workspace owner for help, or sign in on a device where you're still signed in and change it in Settings.",
        fields: [],
        submitLabel: "Back to sign in",
        altText: "Remembered it?", altLabel: "Back to sign in", onAlt: () => go("signin"),
      },
      twofa: {
        title: "Two-step verification",
        subtitle: "Enter the 6-digit code from your authenticator app. Lost your phone? Use one of your backup codes instead.",
        fields: [F("auCode", "Verification or backup code", "text", "123 456")],
        submitLabel: busy ? "Checking…" : "Verify",
        altText: "Not you?", altLabel: "Use a different account",
        onAlt: () => { void signOut().then(() => { setForm((f) => ({ ...f, auCode: "", auPw: "" })); go("signin"); }); },
      },
    };

    const submit = async () => {
      const email = emailValue.trim().toLowerCase();
      if (step === "forgot") { go("signin"); return; }
      if (step === "signin") {
        if (!EMAIL_RE.test(email)) return setError("Enter the email address you sign in with.");
        if (!form.auPw) return setError("Enter your password.");
        await signIn("password", { email, password: form.auPw, flow: "signIn" });
        setForm((f) => ({ ...f, auPw: "" }));
        return;
      }
      if (step === "signup") {
        const name = form.auName.trim();
        if (!name) return setError("Add your name so teammates know who you are.");
        if (!EMAIL_RE.test(email)) return setError("Enter a valid work email.");
        if (!strongEnough(form.auPw)) return setError("Use 8 or more characters, with at least one letter and one number.");
        if (!form.auTerms) return setError("Agree to the Terms of Service and Privacy Policy to continue.");
        await signIn("password", { email, password: form.auPw, name, flow: "signUp" });
        setForm((f) => ({ ...f, auPw: "" }));
        return;
      }
      if (step === "twofa") {
        const code = form.auCode.trim();
        if (!code) return setError("Enter the code from your authenticator app.");
        const res = await verifySecondStep({ code });
        if (res.usedBackup) setNotice("Backup code used. " + res.backupLeft + " left.");
      }
    };

    const termsOn = !!form.auTerms;
    return {
      ready: !isLoading,
      termsUrl: "#terms",
      privacyUrl: "#privacy",
      fullBtn: { style: { width: "100%", justifyContent: "center" }, disabled: busy },
      auth: Object.assign({ showForgot: false, showTerms: false }, V[step], {
        termsOn,
        termsBg: termsOn ? "var(--text-primary)" : "var(--surface-default)",
        termsBorder: termsOn ? "var(--text-primary)" : "var(--border-strong)",
        onTerms: () => { setForm((f) => ({ ...f, auTerms: !termsOn })); setError(""); },
        error: error || inviteError, hasError: !!(error || inviteError), notice, hasNotice: !!notice,
        onForgot: () => go("forgot"),
        onSubmit: (e?: FormEvent) => {
          if (e && e.preventDefault) e.preventDefault();
          if (busy) return;
          setBusy(true);
          submit().catch((err) => setError(messageFor(err, step))).finally(() => setBusy(false));
        },
      }),
    };
  }, [form, step, busy, error, notice, isLoading, invite, inviteOk, emailValue, inviteError, signIn, signOut, verifySecondStep]);

  return <AuthView v={v} />;
}
