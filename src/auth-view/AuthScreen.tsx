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
import { useCallback, useEffect, useMemo, useRef, useState, useSyncExternalStore, type FormEvent } from "react";
import { api } from "../../convex/_generated/api";
import { postNative, shellFeature } from "@/shared/nativeShell";
import AuthView from "./generated/AuthView";
import { shouldStepBack } from "./backNav";

type Step = "signin" | "signup" | "forgot" | "reset" | "twofa";

const EMAIL_RE = /^[^\s@]+@[^\s@]+\.[^\s@]+$/;
const strongEnough = (pw: string) => pw.length >= 8 && /[a-z]/i.test(pw) && /\d/.test(pw);
const PASSWORD_RULE = "Use 8 or more characters, with at least one letter and one number.";
const RESEND_SECONDS = 30;

/** ?email= (from the website's "Get started" form) fills the email in. Read after hydration. */
const noSubscribe = () => () => {};
function urlEmail(): string {
  const e = (new URLSearchParams(window.location.search).get("email") || "").trim().slice(0, 254);
  return /^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(e) ? e : "";
}

/** Where to go after signing in: a same-origin path from ?next=, otherwise the app home. */
function afterSignIn(): string {
  if (typeof window === "undefined") return "/home";
  const next = new URLSearchParams(window.location.search).get("next");
  if (next && next.startsWith("/") && !next.startsWith("//") && !next.startsWith("/\\")) return next;
  return "/home";
}


/** Apps that run Google and Apple sign-in outside their web view (Google refuses web views). */
const shellOAuth = () => shellFeature("oauth");

/**
 * Where Google or Apple sends the person back: this same page (an invite link keeps its token;
 * ?start= is dropped), where Convex Auth finishes the sign-in. The apps sign in in a browser, which
 * lands on /oauth/done and hands the code back to the app (taskeni://auth-callback).
 */
function oauthRedirectTo(): string {
  const params = new URLSearchParams(window.location.search);
  params.delete("start");
  const q = params.toString();
  const here = window.location.pathname + (q ? "?" + q : "");
  if (!shellOAuth()) return here;
  // The iPhone/iPad sign-in sheet (and Android's Custom Tab, "oauthRedirect") closes itself on the
  // redirect back to the app, so /oauth/done skips its page there (app=ios); a desktop browser tab shows it.
  return "/oauth/done?" + (shellFeature("appleNative") || shellFeature("oauthRedirect") ? "app=ios&" : "") + "path=" + encodeURIComponent(here);
}

const hex = (buf: ArrayBuffer) => Array.from(new Uint8Array(buf), (b) => b.toString(16).padStart(2, "0")).join("");

/**
 * Sign in with Apple in the iPhone and iPad app ("appleNative"): the app shows Apple's own sheet and
 * hands back the identity token. This page makes a one-time nonce and the app asks Apple to put its
 * SHA-256 in the token, so the backend can tell the token was made for this sign-in. Null when the
 * person closes the sheet.
 */
async function nativeAppleCredential(): Promise<{ identityToken: string; nonce: string; name: string } | null> {
  const nonce = hex(crypto.getRandomValues(new Uint8Array(32)).buffer);
  const hashed = hex(await crypto.subtle.digest("SHA-256", new TextEncoder().encode(nonce)));
  return new Promise((resolve) => {
    const onEvent = (e: Event) => {
      const d = ((e as CustomEvent).detail || {}) as { type?: string; identityToken?: unknown; name?: unknown; handled?: boolean };
      if (d.type !== "appleCredential" && d.type !== "appleCancelled") return;
      window.removeEventListener("taskeni-native", onEvent);
      d.handled = true;
      resolve(d.type === "appleCredential" && typeof d.identityToken === "string"
        ? { identityToken: d.identityToken, nonce, name: typeof d.name === "string" ? d.name : "" }
        : null);
    };
    window.addEventListener("taskeni-native", onEvent);
    if (!postNative({ type: "appleSignIn", nonce: hashed })) { window.removeEventListener("taskeni-native", onEvent); resolve(null); }
  });
}

function messageFor(err: unknown, step: Step): string {
  if (err instanceof ConvexError && typeof err.data === "string") return err.data;
  const raw = err instanceof Error ? err.message : String(err);
  if (step === "reset") {
    if (/TooManyFailedAttempts|rate/i.test(raw)) return "Too many attempts. Wait a few minutes, then try again.";
    // Convex Auth reports a wrong, used, or expired code (or an unknown address) as a plain error.
    return "That code didn't work or has expired.";
  }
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
  const [form, setForm] = useState({ auName: "", auEmail: "", auPw: "", auPw2: "", auCode: "", auResetCode: "", auTerms: false });
  const emailFromUrl = useSyncExternalStore(noSubscribe, urlEmail, () => "");
  const [error, setError] = useState("");
  const [notice, setNotice] = useState("");
  const [busy, setBusy] = useState(false);
  // Seconds until "Resend code" can be used again.
  const [cooldown, setCooldown] = useState(0);
  // Guards against accepting the same invite twice while the first request is in flight.
  const accepting = useRef(false);

  const inviteOk = !!invite && invite.status === "pending";
  // A signed-in session that still owes its second step always shows the code screen.
  const step: Step = boot && boot.signedIn && boot.mfaRequired ? "twofa" : chosenStep;
  // The invited address fills in until the person types their own.
  const emailValue = form.auEmail || invite?.email || emailFromUrl;
  const inviteError = invite && invite.status !== "pending" ? "That invitation is no longer valid. Ask the workspace owner to send a new one." : "";

  useEffect(() => {
    if (cooldown <= 0) return;
    const t = setTimeout(() => setCooldown((c) => c - 1), 1000);
    return () => clearTimeout(t);
  }, [cooldown]);

  // Signed in already when the page settled (not signed in here): this visit came from history or a link.
  // (Declared before the redirect effect below, so it runs first.)
  const arrivedSignedIn = useRef<boolean | null>(null);
  useEffect(() => {
    if (arrivedSignedIn.current === null && !isLoading) arrivedSignedIn.current = isAuthenticated;
  }, [isLoading, isAuthenticated]);
  const steppedBack = useRef(false);

  // Once signed in: the second step if the account has one, then the invite, then ?next= or the app.
  useEffect(() => {
    if (!isAuthenticated || !boot || !boot.signedIn || boot.mfaRequired) return;
    // Back onto this page while signed in: keep going back (Back must not lead into a loop);
    // the app opens anyway if there's nothing earlier to go back to.
    if (!inviteToken && !steppedBack.current && shouldStepBack(!!arrivedSignedIn.current)) {
      steppedBack.current = true;
      window.history.back();
      const t = setTimeout(() => router.replace(afterSignIn()), 700);
      return () => clearTimeout(t);
    }
    if (inviteToken && inviteOk && !accepting.current) {
      accepting.current = true;
      acceptInvitation({ token: inviteToken })
        .then(() => router.replace(afterSignIn()))
        .catch((e) => { setError(messageFor(e, "signin")); accepting.current = false; });
      return;
    }
    if (!inviteToken || (invite !== undefined && !inviteOk)) router.replace(afterSignIn());
  }, [isAuthenticated, boot, inviteToken, inviteOk, invite, acceptInvitation, router]);

  // Continue with Google or Apple. Resolves false when the person closes Apple's sheet in the app.
  const signInWith = useCallback(async (provider: "google" | "apple"): Promise<boolean> => {
    if (provider === "apple" && shellFeature("appleNative")) {
      const credential = await nativeAppleCredential();
      if (!credential) return false;
      await signIn("apple-native", credential);
      return true;
    }
    await signIn(provider, { redirectTo: oauthRedirectTo() });
    return true;
  }, [signIn]);

  // ?start=google or ?start=apple (the iPhone and iPad apps' welcome buttons): start it straight
  // away, once. The address loses ?start= first, so coming back (or cancelling and reloading)
  // doesn't repeat it.
  const autoStart = useRef(false);
  useEffect(() => {
    if (autoStart.current || isLoading || isAuthenticated) return;
    const params = new URLSearchParams(window.location.search);
    const provider = params.get("start");
    if ((provider !== "google" && provider !== "apple") || params.has("code")) return;
    autoStart.current = true;
    params.delete("start");
    const q = params.toString();
    window.history.replaceState(window.history.state, "", window.location.pathname + (q ? "?" + q : ""));
    signInWith(provider).catch((err) => setError(messageFor(err, "signin")));
  }, [isLoading, isAuthenticated, signInWith]);

  // In the iPhone/iPad app the sign-in page may be out of sight (the welcome screen's Google and
  // Apple buttons): the app shows problems natively.
  useEffect(() => {
    if (!error || !shellFeature("appleNative")) return;
    postNative({ type: "authError", message: error });
  }, [error]);

  // The message sits above the form and the button below it: on a short screen, bring the message back
  // into view each time a try ends with one.
  useEffect(() => {
    if (error && !busy) document.getElementById("auth-error")?.scrollIntoView({ block: "nearest" });
  }, [error, busy]);

  const v = useMemo(() => {
    const set = (key: keyof typeof form) => (e: { target: { value: string } }) => {
      setForm((f) => ({ ...f, [key]: e.target.value }));
      setError("");
    };
    // Autocomplete hints let password managers and one-time-code autofill do their job.
    const AUTOCOMPLETE: Record<string, string> = {
      auName: "name",
      auEmail: "email",
      auPw: step === "signup" || step === "reset" ? "new-password" : "current-password",
      auPw2: "new-password",
      auCode: "one-time-code",
      auResetCode: "one-time-code",
    };
    const F = (key: keyof typeof form, label: string, type: string, placeholder: string, hint = "") => ({
      key, label, type, placeholder, hint, value: key === "auEmail" ? emailValue : String(form[key] || ""), onChange: set(key),
      autoComplete: AUTOCOMPLETE[key], inputMode: key === "auCode" ? "text" : key === "auResetCode" ? "numeric" : undefined,
      maxLength: key === "auResetCode" ? 12 : undefined,
    });
    const go = (s: Step) => { setStep(s); setError(""); setNotice(""); };
    const shownEmail = emailValue.trim().toLowerCase();

    // Asks for a reset code. An unknown address looks exactly like a known one, so nobody can use
    // this to find out who has an account; only friendly (ConvexError) problems are shown.
    const sendResetCode = async (email: string) => {
      try {
        await signIn("password", { flow: "reset", email });
      } catch (err) {
        if (err instanceof ConvexError) throw err;
      }
      setCooldown(RESEND_SECONDS);
    };
    const resend = () => {
      if (busy || cooldown > 0) return;
      setBusy(true);
      setError("");
      setNotice("");
      sendResetCode(shownEmail)
        .then(() => setNotice("We sent a new code. Use the newest one."))
        .catch((err) => setError(messageFor(err, "forgot")))
        .finally(() => setBusy(false));
    };
    const wsName = inviteOk ? invite!.workspaceName : null;
    // Continue with Google or Apple (see oauthRedirectTo). Apps that can't run them outside their
    // web view keep email and password.
    const inShell = typeof window !== "undefined" && !!(window as unknown as { TaskeniNative?: unknown }).TaskeniNative;
    const continueWith = (provider: "google" | "apple") => () => {
      if (busy) return;
      setBusy(true);
      setError("");
      signInWith(provider)
        .then((started) => { if (!started) setBusy(false); })
        .catch((err) => { setError(messageFor(err, step)); setBusy(false); });
    };
    const oauth = !inShell || shellOAuth();
    const google = (note: string) => (oauth ? { label: "Continue with Google", onClick: continueWith("google"), disabled: busy, note } : undefined);
    const apple = oauth ? { label: "Continue with Apple", onClick: continueWith("apple"), disabled: busy } : undefined;
    const V: Record<Step, Record<string, unknown>> = {
      signin: {
        title: wsName ? "Sign in to join " + wsName : "Sign in to Taskeni",
        subtitle: wsName ? "You already have a Taskeni account. Sign in to accept the invitation." : "Welcome back.",
        fields: [F("auEmail", "Email", "email", "you@company.com"), F("auPw", "Password", "password", "Your password")],
        showForgot: true,
        google: google(""),
        apple,
        submitLabel: busy ? "Signing in…" : "Sign in",
        altText: "New to Taskeni?", altLabel: "Create an account", onAlt: () => go("signup"),
      },
      signup: {
        title: wsName ? "Join " + wsName : "Create your account",
        subtitle: wsName ? "You were invited to this workspace on Taskeni. Create your account to join." : "Set up your workspace in about a minute.",
        fields: [
          F("auName", "Full name", "text", "Alex Morgan"),
          F("auEmail", "Work email", "email", "you@company.com"),
          F("auPw", "Password", "password", "At least 8 characters", PASSWORD_RULE),
        ],
        showTerms: true,
        google: google("By continuing with Google or Apple, you agree to the Terms of Service and Privacy Policy."),
        apple,
        submitLabel: busy ? "Creating account…" : "Create account",
        altText: "Already have an account?", altLabel: "Sign in", onAlt: () => go("signin"),
      },
      forgot: {
        title: "Reset your password",
        subtitle: "Enter the email you sign in with and we'll send you a code.",
        fields: [F("auEmail", "Email", "email", "you@company.com")],
        submitLabel: busy ? "Sending…" : "Send code",
        altText: "Remembered it?", altLabel: "Back to sign in", onAlt: () => go("signin"),
      },
      reset: {
        title: "Check your email",
        subtitle: "If " + (shownEmail || "that address") + " has a Taskeni account, we sent it an 8-digit code. It expires in 15 minutes. Then choose a new password.",
        usernameHint: shownEmail,
        fields: [
          F("auResetCode", "Code from the email", "text", "12345678"),
          F("auPw", "New password", "password", "At least 8 characters", PASSWORD_RULE),
          F("auPw2", "Confirm new password", "password", "Type it again"),
        ],
        link: { label: cooldown > 0 ? "Resend code in " + cooldown + " s" : "Resend code", onClick: resend, disabled: busy || cooldown > 0 },
        submitLabel: busy ? "Saving…" : "Save password",
        altText: "Wrong address?", altLabel: "Use a different email", onAlt: () => go("forgot"),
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
      if (step === "forgot") {
        if (!EMAIL_RE.test(email)) return setError("Enter the email address you sign in with.");
        await sendResetCode(email);
        setForm((f) => ({ ...f, auEmail: email, auResetCode: "", auPw: "", auPw2: "" }));
        go("reset");
        return;
      }
      if (step === "reset") {
        const code = form.auResetCode.replace(/\s/g, "");
        if (!/^\d{8}$/.test(code)) return setError("Enter the 8-digit code from the email.");
        if (!strongEnough(form.auPw)) return setError(PASSWORD_RULE);
        if (form.auPw !== form.auPw2) return setError("The two passwords don't match.");
        // Success signs this browser in (the server signs out every other session); the effect
        // above then moves on to the app.
        await signIn("password", { flow: "reset-verification", email, code, newPassword: form.auPw });
        setForm((f) => ({ ...f, auPw: "", auPw2: "", auResetCode: "" }));
        return;
      }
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
        if (!strongEnough(form.auPw)) return setError(PASSWORD_RULE);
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
      auth: Object.assign({ showForgot: false, showTerms: false, google: undefined, apple: undefined }, V[step], {
        termsOn,
        termsBg: termsOn ? "var(--text-primary)" : "var(--surface-default)",
        termsBorder: termsOn ? "var(--text-primary)" : "var(--border-strong)",
        onTerms: () => { setForm((f) => ({ ...f, auTerms: !termsOn })); setError(""); },
        error: error || inviteError, hasError: !!(error || inviteError), notice, hasNotice: !!notice,
        onForgot: () => { setForm((f) => ({ ...f, auPw: "" })); go("forgot"); },
        onSubmit: (e?: FormEvent) => {
          if (e && e.preventDefault) e.preventDefault();
          if (busy) return;
          setBusy(true);
          submit().catch((err) => setError(messageFor(err, step))).finally(() => setBusy(false));
        },
      }),
    };
  }, [form, step, busy, error, notice, cooldown, isLoading, invite, inviteOk, emailValue, inviteError, signIn, signInWith, signOut, verifySecondStep]);

  return <AuthView v={v} />;
}
