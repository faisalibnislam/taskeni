import type { FeaturePage } from "../types";
import { IOS_LIVE } from "../../ui";

const page: FeaturePage = {
  slug: "apps",
  kind: "feature",
  nav: "Apps",
  icon: "smartphone",
  title: IOS_LIVE ? "Taskeni for iPhone, iPad, and Mac: native apps, live now" : "Taskeni for iPhone, iPad, and Mac: native apps",
  metaDescription:
    "Native Taskeni apps for iPhone, iPad, and Mac, in sync with the web. A Home for today, widgets, a Live Activity timer, and a Mac menu bar with quick add.",
  eyebrow: "Apps",
  h1: IOS_LIVE ? "Native on iPhone, iPad, and Mac. Live now." : "Native on iPhone, iPad, and Mac.",
  intro:
    "The same boards on every screen, in sync with the web. On iPhone, Home shows what's overdue, due today, and coming up. On iPad, Keni AI opens beside your work. On the Mac, Taskeni lives in your menu bar.",
  mock: "mytasks",
  highlights: [
    { title: "iPhone and iPad", body: "A native Home, swipe to complete, widgets, Siri, and a Live Activity for the timer." },
    { title: "Mac", body: "Windows and tabs, and a menu bar with quick add, Today, Upcoming, and your Inbox." },
    { title: "Any browser", body: "Windows, Linux, Chromebooks, and Android: install Taskeni from the browser." },
    { title: "Same account, same data", body: "Everything stays in sync with the web app as you work." },
  ],
  sections: [
    {
      title: "iPhone and iPad",
      body: "Built for the moments you don't want to open a full board, with the web's typeface, boards, cards, and task page.",
      bullets: [
        "A native **Home** with what's overdue, due today, and due in the next 7 days, plus task details, your **Inbox**, and **search**.",
        "**Swipe** to complete, and **quick add** that works offline and syncs when you're back.",
        "Home Screen **widgets**, **Siri and Shortcuts**, and the **Share sheet** to send a link or text into a board.",
        "**Push notifications**, and a **Live Activity** for the running timer on iPhone.",
        "On iPad: the sidebar with your starred boards, and **Keni AI** beside your work.",
      ],
    },
    {
      title: "The Mac app and its menu bar",
      body:
        "[Download Taskeni for Mac](/download#mac). Boards open in windows or tabs and reopen where you left them. The **menu bar** holds a quick add bar (⌃⌥Space from any app) that reads dates, times, people, and labels as you type, plus **Today**, **Upcoming**, and your **Inbox**, so you can tick work off without opening a window. The running timer sits there too. Mentions and reminders arrive as Mac notifications with a badge on the Dock icon. It's signed and notarized by Apple and updates itself.",
    },
    {
      title: "Install from the browser on everything else",
      body:
        "On Windows, Linux, Chromebooks, and Android, open [app.taskeni.app](https://app.taskeni.app) and install it, and it opens in its own window with its own icon.",
      bullets: [
        "**Chrome or Edge on a computer:** use the install button in the address bar.",
        "**Chrome on Android:** the menu → Install app.",
      ],
    },
  ],
  related: ["notifications", "time-tracking", "ai", "views"],
  faq: [
    {
      q: "Is there an iPhone and iPad app?",
      a: IOS_LIVE
        ? "Yes. The native iPhone and iPad app is available now and free on every plan. See [Download](/download#ios)."
        : "Yes. The native iPhone and iPad app is coming to the App Store soon, free on every plan. The Mac app is [available now](/download#mac).",
    },
    {
      q: "Is there a Mac app?",
      a: "Yes. [Download it here](/download#mac). It runs on Macs with Apple silicon or Intel, on macOS 26 Tahoe or later, and is free on every plan.",
    },
    {
      q: "Is there an Android app?",
      a: "Not a native one. On Android, install Taskeni from Chrome (menu → Install app) to get its own icon and push notifications.",
    },
    {
      q: "Do the apps cost extra?",
      a: "No. The apps are free on every plan, Free included, and use your existing account and workspaces.",
    },
    {
      q: "Does Taskeni work offline?",
      a: "Partly. The apps keep showing what's loaded, and quick add works fully offline and syncs when you're back. The web app queues your edits until the connection returns.",
    },
  ],
};

export default page;
