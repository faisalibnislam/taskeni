import type { FeaturePage } from "../types";
import { IOS_ON_APP_STORE } from "../../ui";
import { TESTFLIGHT_URL } from "../../apps";

const page: FeaturePage = {
  slug: "apps",
  kind: "feature",
  nav: "Apps",
  icon: "smartphone",
  title: "Apps for Mac, Windows, Linux, iPhone and Android | Taskeni",
  metaDescription:
    "Taskeni on every screen, in sync with the web: a Mac menu bar, a tray app for Windows and Linux, and iPhone, iPad and Android apps with widgets.",
  eyebrow: "Apps",
  h1: "Taskeni on every screen you work on",
  intro:
    "Every app runs the same Taskeni as the web, so new features arrive the day they ship. Each one adds what its platform does best. All of them are free on every plan.",
  mock: "mytasks",
  highlights: [
    { title: "iPhone and iPad", body: "Every board and view, plus widgets, Siri, notifications and a Live Activity for the timer." },
    { title: "Mac", body: "Windows and tabs, and a menu bar with quick add, Today, Upcoming and your Inbox." },
    { title: "Windows and Linux", body: "A tray icon, quick add from any app, notifications and automatic updates." },
    { title: "Android", body: "For phones, tablets and foldables, with widgets and the Share sheet." },
  ],
  sections: [
    {
      title: "iPhone and iPad",
      body: "Every board and view from the web, with your Inbox, search and Keni AI, laid out for touch.",
      bullets: [
        "Home Screen widgets for Due Today, Due and Overdue, and Quick Add.",
        "Siri and Shortcuts to add, open and complete tasks, and the Share sheet to turn a link or text into a task.",
        "Push notifications, an unread badge and, on iPhone, a Live Activity for the running timer.",
      ],
    },
    {
      title: "Mac",
      body:
        "[Download for Mac](/download#mac). Boards open in windows or tabs and reopen where you left them. The menu bar holds quick add (⌃⌥Space from any app), Today, Upcoming, your Inbox and the running timer. The app is signed and notarized by Apple and updates itself.",
    },
    {
      title: "Windows and Linux",
      body:
        "[Download for Windows or Linux](/download#all). The tray icon has Open, Quick Add, Stop Timer and your boards, and the app checks for updates on its own.",
      bullets: [
        "Quick add from any app with Ctrl+Alt+Space.",
        "Inbox notifications, with your unread count on the Windows taskbar icon.",
        "An installer or MSI for Windows 10 and 11.",
        "AppImage, .deb and .rpm for Linux on x86_64 and ARM64.",
      ],
    },
    {
      title: "Android and the browser",
      body:
        "[Download for Android](/download#android) on phones, tablets and foldables, with widgets for Today and the running timer, and the Share sheet. Until it's on Google Play, the app checks for a newer version each day.\n\nTaskeni also runs at [app.taskeni.app](https://app.taskeni.app) in any browser, Chromebooks included. In Chrome or Edge, install it from the address bar for its own window and notifications.",
    },
  ],
  related: ["notifications", "time-tracking", "ai", "views"],
  faq: [
    {
      q: "Is there an iPhone and iPad app?",
      a: IOS_ON_APP_STORE
        ? "Yes. The iPhone and iPad app is on the App Store and free on every plan. See [Download](/download#ios)."
        : TESTFLIGHT_URL
          ? "Yes. It's in public beta: [join it on TestFlight](" + TESTFLIGHT_URL + "), free on every plan. It comes to the App Store after the beta."
          : "Yes. The iPhone and iPad app is coming to the App Store soon, free on every plan.",
    },
    {
      q: "Which Macs does the Mac app run on?",
      a: "Macs with Apple silicon or Intel, on macOS 26 Tahoe or later. [Download it here](/download#mac).",
    },
    {
      q: "How do I install the Android app?",
      a: "[Download it here](/download#android) for Android 12 or later. It isn't on Google Play yet, so Android asks you to allow installing it from your browser.",
    },
    {
      q: "Does Taskeni work offline?",
      a: "Mostly. Boards you've opened stay readable offline, and your edits are saved on the device and sent when you're back online.",
    },
  ],
};

export default page;
