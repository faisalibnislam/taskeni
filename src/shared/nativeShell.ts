/*
 * The page's side of the native shells (docs/CROSS_PLATFORM.md › The bridge). Every app (Mac,
 * iPhone/iPad, Android, Windows, Linux) wraps this web app in the system web view, injects
 * `window.TaskeniNative` before any page script runs, and takes messages over one transport:
 *
 *   webkit   Apple (WKWebView): window.webkit.messageHandlers.taskeni.postMessage(msg)
 *   android  Android (WebViewCompat.addWebMessageListener, object "taskeniAndroid"):
 *            window.taskeniAndroid.postMessage(JSON.stringify(msg))
 *   tauri    Windows and Linux (Tauri 2): window.__TAURI_INTERNALS__.invoke('taskeni_message', { msg })
 *
 * Shells answer with `taskeni-native` CustomEvents on window. The full contract (every message and
 * event, with fields) is in docs/CROSS_PLATFORM.md.
 */

export type NativePlatform = "macos" | "ios" | "android" | "windows" | "linux";
export type NativeTransport = "webkit" | "android" | "tauri";

export const NATIVE_PLATFORMS: readonly NativePlatform[] = ["macos", "ios", "android", "windows", "linux"];

/** What a shell injects as window.TaskeniNative. */
export interface TaskeniNativeInfo {
  platform: NativePlatform;
  version?: string;
  deviceId?: string;
  deviceName?: string;
  linkedWorkspaceId?: string | null;
  /** What the shell can do: "oauth", "oauthRedirect", "appleNative", … */
  features?: string[];
}

export type NativeMessage = { type: string } & Record<string, unknown>;

type ShellWindow = {
  TaskeniNative?: Partial<TaskeniNativeInfo> & Record<string, unknown>;
  webkit?: { messageHandlers?: { taskeni?: { postMessage(m: unknown): void } } };
  taskeniAndroid?: { postMessage(m: string): void };
  __TAURI_INTERNALS__?: { invoke(cmd: string, args?: unknown): unknown };
};

/** The transport each platform's shell provides, so a stray object from another one isn't picked. */
const PLATFORM_TRANSPORT: Record<NativePlatform, NativeTransport> = {
  macos: "webkit", ios: "webkit", android: "android", windows: "tauri", linux: "tauri",
};

const ORDER: NativeTransport[] = ["webkit", "android", "tauri"];

const win = (w?: unknown): ShellWindow | null => (w ?? (typeof window !== "undefined" ? window : null)) as ShellWindow | null;

function available(w: ShellWindow, t: NativeTransport): boolean {
  if (t === "webkit") return !!(w.webkit && w.webkit.messageHandlers && w.webkit.messageHandlers.taskeni && typeof w.webkit.messageHandlers.taskeni.postMessage === "function");
  if (t === "android") return !!(w.taskeniAndroid && typeof w.taskeniAndroid.postMessage === "function");
  return !!(w.__TAURI_INTERNALS__ && typeof w.__TAURI_INTERNALS__.invoke === "function");
}

const isPlatform = (p: unknown): p is NativePlatform => typeof p === "string" && (NATIVE_PLATFORMS as readonly string[]).includes(p);

/**
 * Which transport this page can talk over: the one that belongs to TaskeniNative.platform when it's
 * there, otherwise the first available (webkit, android, tauri). Null outside a shell.
 */
export function nativeTransport(w?: unknown): NativeTransport | null {
  const x = win(w);
  if (!x || !x.TaskeniNative) return null;
  const own = isPlatform(x.TaskeniNative.platform) ? PLATFORM_TRANSPORT[x.TaskeniNative.platform] : null;
  if (own) return available(x, own) ? own : null;
  return ORDER.find((t) => available(x, t)) ?? null;
}

/**
 * The shell's info when this page runs inside a Taskeni app, else null. `platform` is always one of
 * NATIVE_PLATFORMS: a shell that doesn't name one is taken by its transport (an Apple web view
 * without a platform is the iPhone/iPad app, as before the platforms were spelled out). Returns the
 * same object each call (useSyncExternalStore needs a stable snapshot).
 */
export function nativeShell(w?: unknown): TaskeniNativeInfo | null {
  const x = win(w);
  const t = nativeTransport(x);
  if (!x || !t || !x.TaskeniNative) return null;
  const info = x.TaskeniNative;
  if (isPlatform(info.platform)) return info as TaskeniNativeInfo;
  const guess: NativePlatform | null = t === "webkit" ? "ios" : t === "android" ? "android" : null;
  if (!guess) return null; // Tauri must say windows or linux
  // A normalised copy, cached per injected object (the shell's object may be frozen).
  let copy = normalised.get(info);
  if (!copy) normalised.set(info, (copy = { ...(info as TaskeniNativeInfo), platform: guess }));
  return copy;
}

const normalised = new WeakMap<object, TaskeniNativeInfo>();

/** Whether the shell lists `name` in TaskeniNative.features. */
export function shellFeature(name: string, w?: unknown): boolean {
  const shell = nativeShell(w);
  return !!(shell && Array.isArray(shell.features) && shell.features.includes(name));
}

/** Sends a message to the shell. False outside a shell or when the shell is gone. */
export function postNative(msg: NativeMessage, w?: unknown): boolean {
  const x = win(w);
  const t = nativeTransport(x);
  if (!x || !t) return false;
  try {
    if (t === "webkit") x.webkit!.messageHandlers!.taskeni!.postMessage(msg);
    else if (t === "android") x.taskeniAndroid!.postMessage(JSON.stringify(msg));
    else {
      const p = x.__TAURI_INTERNALS__!.invoke("taskeni_message", { msg });
      if (p && typeof (p as Promise<unknown>).catch === "function") (p as Promise<unknown>).catch(() => { /* the app went away */ });
    }
    return true;
  } catch {
    return false; // the app went away
  }
}

/** Desktop shells with menus (Go menu, Dock/tray menu) that want the board list. */
export const isDesktopShell = (p: NativePlatform | null | undefined) => p === "macos" || p === "windows" || p === "linux";

/** "Mac app", "Android app", …: how Settings and the token list name each shell. */
export const PLATFORM_LABELS: Record<NativePlatform, string> = {
  macos: "Mac app", ios: "iPhone and iPad app", android: "Android app", windows: "Windows app", linux: "Linux app",
};
