import { describe, expect, it } from "vitest";
import { ANDROID_DOWNLOADS, androidLabel, parseAndroidRelease } from "./androidRelease";

const feed = {
  displayVersion: "1.4.07", versionCode: 700, minimumAndroid: "12",
  apk: { url: `${ANDROID_DOWNLOADS}/b700/Taskeni-1.4.07.apk`, size: 7_340_032, sha256: "ab12" },
};

describe("parseAndroidRelease", () => {
  it("reads the feed", () => {
    expect(parseAndroidRelease(feed)).toEqual({ version: "1.4.07", versionCode: 700, minimumAndroid: "12", apk: feed.apk });
  });

  it("only accepts an APK in our own store", () => {
    expect(parseAndroidRelease({ ...feed, apk: { url: "https://evil.example/Taskeni.apk" } })).toBeNull();
    expect(parseAndroidRelease({ ...feed, apk: { url: `${ANDROID_DOWNLOADS}/b700/Taskeni.aab` } })).toBeNull();
    expect(parseAndroidRelease({ displayVersion: "1.4.07" })).toBeNull();
    expect(parseAndroidRelease(null)).toBeNull();
  });

  it("labels the minimum Android", () => {
    expect(androidLabel("12")).toBe("Android 12 or later");
    expect(androidLabel("13.0")).toBe("Android 13 or later");
  });
});
