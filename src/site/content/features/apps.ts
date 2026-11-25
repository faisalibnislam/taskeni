import type { FeaturePage } from "../types";
import { IOS_ON_APP_STORE } from "../../ui";
import { TESTFLIGHT_URL } from "../../apps";

const page: FeaturePage = {
  slug: "apps",
  kind: "feature",
  nav: "Apps",
  icon: "smartphone",
  title: "Taskeni apps for Mac, Windows, Linux, iPhone, iPad, and Android",
  metaDescription:
    "Taskeni on every screen, in sync with the web: a Mac menu bar, a tray app for Windows and Linux, and apps for iPhone, iPad, and Android with widgets and notifications.",
  eyebrow: "Apps",
  h1: "Taskeni on every screen you work on.",
  intro:
    "Every app runs the same Taskeni as the web, so your boards, tasks, and Inbox are all there, and new features arrive the day they ship. Each one adds what its platform does best: the Mac menu bar, a tray icon on Windows and Linux, widgets on phones.",
  mock: "mytasks",
  highlights: [
    { title: "iPhone and iPad", body: "Every board and view from the web, plus widgets, Siri, notifications, and a Live Activity for the timer." },
    { title: "Mac", body: "Windows and tabs, and a menu bar with quick add, Today, Upcoming, and your Inbox." },
    { title: "Windows and Linux", body: "A tray icon, quick add from any app, notifications, and updates that install themselves." },
    { title: "Android", body: "For phones, tablets, and foldables, with widgets and the Share sheet." },
  ],
  sections: [
    {
      title: "iPhone and iPad",
      body: "All of Taskeni from the web, laid out for iPhone and iPad, with the parts only a phone does on top.",
      bullets: [
        "**Every board and view**: Board, List, Table, Calendar, and Timeline, plus your **Inbox**, **search**, and **Keni AI**.",
        "Home Screen **widgets**: Due Today, Due and Overdue, and Quick Add.",
        "**Siri and Shortcuts** to add, open, and complete tasks, and the **Share sheet** to turn a link or text into a task.",
        "**Push notifications** with your unread count on the app icon, and a **Live Activity** for the running timer on iPhone.",
        "**Quick actions** on the app icon: New Task, Inbox, My Tasks, and Search.",
      ],
    },
    {
      title: "The Mac app and its menu bar",
      body:
        "[Download Taskeni for Mac](/download#mac). Boards open in windows or tabs and reopen where you left them. The **menu bar** holds a quick add bar (⌃⌥Space from any app) that reads dates, times, people, and labels as you type, plus **Today**, **Upcoming**, and your **Inbox**, so you can tick work off without opening a window. The running timer sits there too. Mentions and reminders arrive as Mac notifications with a badge on the Dock icon. It's signed and notarized by Apple and updates itself.",
    },
    {
      title: "Windows and Linux",
      body:
        "[Download Taskeni for Windows or Linux](/download#all). It sits in the tray with Open, Quick Add, Stop Timer, and your boards, and checks for updates on its own.",
      bullets: [
        "**Quick add from any app** with Ctrl+Alt+Space.",
        "**Notifications** for your Inbox, with your unread count on the taskbar icon on Windows.",
        "**Windows 10 and 11:** an installer or an MSI.",
        "**Linux:** AppImage, .deb, and .rpm for x86_64 and ARM64.",
      ],
    },
    {
      title: "Android",
      body:
        "[Download Taskeni for Android](/download#android) for phones, tablets, and foldables. The app checks for a newer version each day until it's on Google Play.",
      bullets: [
        "**Every board and view** from the web, laid out for your screen, including tablets and foldables.",
        "Home Screen **widgets** for Today and the running timer.",
        "The **Share sheet** to turn a link or text into a task, and **shortcuts** on the app icon.",
      ],
    },
    {
      title: "Any browser, Chromebooks included",
      body:
        "Taskeni also runs at [app.taskeni.app](https://app.taskeni.app). In Chrome or Edge, use the install button in the address bar to give it its own window and notifications.",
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
      q: "Is there a Mac app?",
      a: "Yes. [Download it here](/download#mac). It runs on Macs with Apple silicon or Intel, on macOS 26 Tahoe or later, and is free on every plan.",
    },
    {
      q: "Is there an Android app?",
      a: "Yes. [Download it here](/download#android) for Android 12 or later. It isn't on Google Play yet, so Android asks you to allow installing it from your browser.",
    },
    {
      q: "Do the apps cost extra?",
      a: "No. The apps are free on every plan, Free included, and use your existing account and workspaces.",
    },
    {
      q: "Is there a Windows or Linux app?",
      a: "Yes. [Download it here](/download#all) for Windows 10 and 11, or as an AppImage, .deb, or .rpm on Linux. Both are free on every plan.",
    },
    {
      q: "Does Taskeni work offline?",
      a: "Mostly. Boards you've opened stay readable offline, and your edits are saved on the device and sent when you're back online.",
    },
  ],
};

export default page;
