import type { FeaturePage } from "../types";
import { IOS_ON_APP_STORE } from "../../ui";
import { TESTFLIGHT_URL } from "../../apps";

const page: FeaturePage = {
  slug: "apps",
  kind: "feature",
  nav: "Apps",
  icon: "smartphone",
  title: "Apps for Mac, iPhone and iPad | Taskeni",
  metaDescription:
    "Taskeni on your Mac, iPhone and iPad, in sync with the web: a Mac menu bar, iPhone and iPad widgets, Siri and notifications, and any browser for the rest.",
  eyebrow: "Apps",
  h1: "Taskeni on every screen you work on",
  intro:
    "Every app runs the same Taskeni as the web, so new features reach them the day they ship. Each adds things its platform is good at, like widgets on iPhone and the menu bar on Mac. The apps are free on every plan.",
  mock: "mytasks",
  highlights: [
    { title: "iPhone and iPad", body: "Every board and view, plus widgets, Siri, notifications and a Live Activity for the timer." },
    { title: "Mac", body: "Windows and tabs, and a menu bar with quick add, Today, Upcoming and your Inbox." },
    { title: "Any browser", body: "Windows, Linux, Android and Chromebooks use the same Taskeni at app.taskeni.app." },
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
      title: "Windows, Linux, Android and the browser",
      body:
        "On Windows, Linux, Android and Chromebooks, Taskeni runs at [app.taskeni.app](https://app.taskeni.app) in any modern browser, with every board and view. In Chrome or Edge, install it from the address bar for its own window and notifications.",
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
      q: "Is there a Windows, Linux or Android app?",
      a: "Not right now. On those, use Taskeni in your browser at [app.taskeni.app](https://app.taskeni.app); it's the same Taskeni the apps run, and you can install it from Chrome or Edge for its own window.",
    },
    {
      q: "Does Taskeni work offline?",
      a: "Mostly. Boards you've opened stay readable offline, and your edits are saved on the device and sent when you're back online.",
    },
  ],
};

export default page;
