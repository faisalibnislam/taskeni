import { describe, expect, it, vi } from "vitest";
import { nativeShell, nativeTransport, postNative, shellFeature } from "./nativeShell";

const webkit = () => {
  const postMessage = vi.fn();
  return { postMessage, w: { webkit: { messageHandlers: { taskeni: { postMessage } } } } };
};
const android = () => {
  const postMessage = vi.fn();
  return { postMessage, w: { taskeniAndroid: { postMessage } } };
};
const tauri = (result: unknown = Promise.resolve()) => {
  const invoke = vi.fn(() => result);
  return { invoke, w: { __TAURI_INTERNALS__: { invoke } } };
};

describe("nativeTransport", () => {
  it("is null in a plain browser, even with a transport-like object around", () => {
    expect(nativeTransport({})).toBeNull();
    expect(nativeTransport(webkit().w)).toBeNull();
    expect(nativeShell(android().w)).toBeNull();
  });

  it("picks each platform's own transport", () => {
    expect(nativeTransport({ ...webkit().w, TaskeniNative: { platform: "macos" } })).toBe("webkit");
    expect(nativeTransport({ ...webkit().w, TaskeniNative: { platform: "ios" } })).toBe("webkit");
    expect(nativeTransport({ ...android().w, TaskeniNative: { platform: "android" } })).toBe("android");
    expect(nativeTransport({ ...tauri().w, TaskeniNative: { platform: "windows" } })).toBe("tauri");
    expect(nativeTransport({ ...tauri().w, TaskeniNative: { platform: "linux" } })).toBe("tauri");
  });

  it("ignores another platform's transport (Tauri on Linux runs in WebKitGTK)", () => {
    expect(nativeTransport({ ...webkit().w, ...tauri().w, TaskeniNative: { platform: "linux" } })).toBe("tauri");
    expect(nativeTransport({ ...webkit().w, TaskeniNative: { platform: "linux" } })).toBeNull();
    expect(nativeTransport({ ...android().w, TaskeniNative: { platform: "ios" } })).toBeNull();
  });

  it("falls back to the first available transport when the platform is missing or unknown", () => {
    expect(nativeTransport({ ...webkit().w, TaskeniNative: {} })).toBe("webkit");
    expect(nativeTransport({ ...android().w, TaskeniNative: { platform: "tv" } })).toBe("android");
    expect(nativeTransport({ ...tauri().w, TaskeniNative: {} })).toBe("tauri");
  });
});

describe("nativeShell", () => {
  it("returns the injected info", () => {
    const info = { platform: "macos", version: "1.3.07", deviceId: "abc" };
    expect(nativeShell({ ...webkit().w, TaskeniNative: info })).toBe(info);
  });

  it("treats an Apple web view without a platform as the iPhone/iPad app, with a stable frozen-safe copy", () => {
    const info = Object.freeze({ version: "1.0.00" });
    const w = { ...webkit().w, TaskeniNative: info };
    const a = nativeShell(w);
    expect(a && a.platform).toBe("ios");
    expect(nativeShell(w)).toBe(a);
    expect(info).not.toHaveProperty("platform");
  });

  it("needs Tauri shells to say windows or linux", () => {
    expect(nativeShell({ ...tauri().w, TaskeniNative: {} })).toBeNull();
  });

  it("reads features", () => {
    const w = { ...android().w, TaskeniNative: { platform: "android", features: ["oauth", "oauthRedirect"] } };
    expect(shellFeature("oauthRedirect", w)).toBe(true);
    expect(shellFeature("appleNative", w)).toBe(false);
    expect(shellFeature("oauth", {})).toBe(false);
  });
});

describe("postNative", () => {
  const msg = { type: "badge", count: 3 };

  it("posts the object to WebKit", () => {
    const k = webkit();
    expect(postNative(msg, { ...k.w, TaskeniNative: { platform: "macos" } })).toBe(true);
    expect(k.postMessage).toHaveBeenCalledWith(msg);
  });

  it("posts a JSON string to Android", () => {
    const a = android();
    expect(postNative(msg, { ...a.w, TaskeniNative: { platform: "android" } })).toBe(true);
    expect(a.postMessage).toHaveBeenCalledWith(JSON.stringify(msg));
  });

  it("invokes the Tauri command and swallows a rejected promise", async () => {
    const t = tauri(Promise.reject(new Error("gone")));
    expect(postNative(msg, { ...t.w, TaskeniNative: { platform: "windows" } })).toBe(true);
    expect(t.invoke).toHaveBeenCalledWith("taskeni_message", { msg });
    await Promise.resolve();
  });

  it("returns false outside a shell or when the shell throws", () => {
    expect(postNative(msg, {})).toBe(false);
    const w = { webkit: { messageHandlers: { taskeni: { postMessage: () => { throw new Error("gone"); } } } }, TaskeniNative: { platform: "ios" } };
    expect(postNative(msg, w)).toBe(false);
  });
});
