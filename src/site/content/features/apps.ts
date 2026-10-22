import type { FeaturePage } from "../types";

const page: FeaturePage = {
  slug: "apps",
  kind: "feature",
  nav: "Apps",
  icon: "smartphone",
  title: "Taskeni on Mac, iPhone, and iPad, and as an installable web app",
  metaDescription:
    "Download the Taskeni Mac app, with menu bar quick add and notifications. The iPhone and iPad app is coming soon; meanwhile install Taskeni from your browser on any device.",
  eyebrow: "Apps",
  h1: "Taskeni on every screen you work from",
  intro:
    "The Mac app is ready to download. The iPhone and iPad app is built and coming to the App Store; until then you can install Taskeni from your browser as an app on any computer or phone.",
  mock: "mytasks",
  highlights: [
    { title: "Mac app", body: "Download it from taskeni.app/download. It keeps itself up to date." },
    { title: "Install from the browser", body: "Add Taskeni to your dock, Start menu, or Home Screen from any browser." },
    { title: "iPhone and iPad coming soon", body: "A native Home, widgets, Siri, and a Live Activity for the timer." },
    { title: "Same account, same data", body: "Everything stays in sync with the web app as you work." },
  ],
  sections: [
    {
      title: "Install Taskeni from your browser (available now)",
      body:
        "Taskeni is an installable web app. Open [app.taskeni.app](https://app.taskeni.app) and install it, and it opens in its own window with its own icon, like any other app.",
      bullets: [
        "**Chrome or Edge on a computer:** use the install button in the address bar.",
        "**Safari on a Mac:** File → Add to Dock.",
        "**Safari on iPhone or iPad:** Share → Add to Home Screen.",
        "**Chrome on Android:** the menu → Install app.",
      ],
    },
    {
      title: "What the installed app gives you",
      body:
        "Once installed, Taskeni can send push notifications for mentions, assignments, and deadlines, and shows your unread count on its icon. If your connection drops, the app keeps working with what's loaded: edits you make are queued and sent when you're back online, and a banner tells you while it's reconnecting.",
    },
    {
      title: "iPhone and iPad app (coming soon)",
      body: "The iPhone and iPad app is built and on its way to the App Store. It's designed for the moments you don't want to open a full board.",
      bullets: [
        "A native **Home** with what's overdue, due today, and due in the next 7 days, plus task details, your **Inbox**, and **search**.",
        "**Quick add** that works offline and syncs when you're back online.",
        "Home Screen **widgets**, **Siri and Shortcuts**, and the **Share sheet** to send a link or text into Taskeni.",
        "**Push notifications**, and a **Live Activity** for the running timer on iPhone.",
      ],
    },
    {
      title: "The Mac app (available now)",
      body:
        "[Download Taskeni for Mac](/download). Every board opens in its own window or tab, a **menu bar quick add** with a global keyboard shortcut captures a task from any app, and mentions and reminders arrive as Mac notifications with a badge on the Dock icon. It's signed and notarized by Apple and updates itself.",
    },
  ],
  related: ["notifications", "time-tracking", "planning", "views"],
  faq: [
    {
      q: "Is there a Mac app?",
      a: "Yes. [Download it here](/download). It runs on Macs with Apple silicon or Intel, on macOS 15 Sequoia or later, and is free on every plan.",
    },
    {
      q: "Is there an iPhone app?",
      a: "It's built and coming soon, but it isn't in the App Store yet. Until it is, install Taskeni from Safari: Share → Add to Home Screen.",
    },
    {
      q: "When will the iPhone and iPad app be released?",
      a: "We don't have a date to share yet. We'll post it on the [changelog](/changelog) when it's available.",
    },
    {
      q: "Is there an Android app?",
      a: "Not a native one. On Android, install Taskeni from Chrome (menu → Install app) to get its own icon and push notifications.",
    },
    {
      q: "Which plans can install the web app?",
      a: "All of them. Installing Taskeni from the browser works on every plan, Free included, and uses your existing account and workspaces.",
    },
    {
      q: "Does Taskeni work offline?",
      a: "Partly. The installed web app keeps showing what's loaded and queues your edits until the connection returns. The native apps add quick add that works fully offline.",
    },
  ],
};

export default page;
