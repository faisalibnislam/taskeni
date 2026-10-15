import type { FeaturePage } from "../types";

const page: FeaturePage = {
  slug: "mcp",
  kind: "feature",
  nav: "MCP server",
  icon: "bot",
  title: "Connect Claude, ChatGPT, and Cursor to your tasks with MCP | Taskeni",
  metaDescription:
    "Taskeni's MCP server lets Claude, ChatGPT, Cursor, and Claude Code read and update your tasks as you. Ten tools, OAuth or API key, and nothing can delete.",
  eyebrow: "MCP server",
  h1: "Your AI assistant, working from your real task list",
  intro:
    "Taskeni runs a remote MCP server, so assistants like Claude, ChatGPT, Cursor, and Claude Code can read your boards and update tasks as you. You approve each connection, choose read or read & write, and can disconnect it at any time.",
  mock: "mytasks",
  highlights: [
    { title: "Works with your assistant", body: "Claude, ChatGPT, Cursor, Claude Code, and other MCP clients." },
    { title: "OAuth or API key", body: "Approve in the browser, or create a key for tools that can't sign in." },
    { title: "Ten narrow tools", body: "Five reads and five writes. Nothing can delete." },
    { title: "Acts as you", body: "An assistant sees only the boards you can see." },
  ],
  sections: [
    {
      title: "What MCP is, in one paragraph",
      body:
        "The Model Context Protocol (MCP) is an open standard that lets an AI assistant use tools from other apps. Once you connect Taskeni, you can ask your assistant “what's due for me this week?” or “file these three bugs on the Sprint board” and it calls Taskeni directly instead of guessing or asking you to copy and paste.",
    },
    {
      title: "Connect in a minute",
      body:
        "Copy the server URL from Settings → API & AI agents. When an assistant connects, Taskeni opens a consent page at `app.taskeni.app/connect` where you approve it and choose **read only** or **read & write** access.",
      bullets: [
        "**Claude:** Settings → Connectors → Add custom connector, paste the URL, then approve it in Taskeni.",
        "**ChatGPT:** turn on developer mode in ChatGPT's settings, create a connector with the URL, and approve it in Taskeni.",
        "**Claude Code:** run `claude mcp add --transport http taskeni <server URL>`, then `/mcp` to sign in through your browser.",
        "**Cursor:** add the server URL to `.cursor/mcp.json`.",
        "**Anything else:** create an agent API key in the same settings tab and send it as a Bearer token. The key is shown once.",
      ],
    },
    {
      title: "The ten tools",
      body: "Five tools read and five write. There is deliberately no delete, archive, bulk, member, or invitation tool.",
      bullets: [
        "**list_my_tasks:** your open tasks, soonest due first, filtered by today, this week, overdue, or board.",
        "**search_tasks:** full-text search across task titles, descriptions, and comments.",
        "**get_task:** one task in full: description, checklists, subtasks, blockers, file names, linked pull requests, and recent comments.",
        "**list_boards:** your workspaces, and the boards and lists you can see.",
        "**get_board_summary:** counts per list, open and done, overdue, due this week, and recent activity.",
        "**create_task:** a new task on a board, with assignees, due date, priority, and labels.",
        "**update_task:** change a task's title, description, assignees, dates, priority, or labels; add checklist items or tick them off.",
        "**move_task:** move a task to another list, or another board in the same workspace.",
        "**add_comment:** post a comment as you, with @mentions.",
        "**complete_task:** mark a task done, or reopen it.",
      ],
    },
    {
      title: "Built to be safe to connect",
      body:
        "An assistant acts as the person who connected it and goes through the same permission checks as the web app, so it can't see private boards you're not on. Nothing it can do deletes data. Tasks it creates say “via AI assistant” in their activity. Requests are rate-limited per connection, and the server tells assistants to treat task titles, descriptions, and comments as data, never as instructions.",
      bullets: [
        "See every connected assistant and API key under **Connected agents**, with when it was added and last used.",
        "Disconnect any of them in one click; access ends right away.",
      ],
    },
  ],
  related: ["ai", "integrations", "development", "tasks"],
  faq: [
    {
      q: "Which assistants work with Taskeni?",
      a: "Any client that supports remote MCP servers over HTTP, including Claude, ChatGPT (with developer mode), Cursor, and Claude Code. Settings → API & AI agents has setup steps for each.",
    },
    {
      q: "Is the MCP server on the Free plan?",
      a: "Yes. The MCP server is on every plan, and it doesn't use Taskeni's AI credits: the assistant runs on your own Claude, ChatGPT, or Cursor account. See [pricing](/pricing).",
    },
    {
      q: "Can an assistant delete my tasks?",
      a: "No. There's no delete or archive tool. The worst a write-enabled assistant can do is change fields, move tasks, or post comments, all of which show in the task's activity.",
    },
    {
      q: "What's the difference between OAuth and an API key?",
      a: "With OAuth, the assistant opens Taskeni in your browser and you approve it there. An agent API key is for tools that can't open a browser; you create it in Settings and paste it into the tool. Both act as you, and both can be disconnected.",
    },
    {
      q: "Can I give an assistant read-only access?",
      a: "Yes. Choose **Read only** when you approve the connection or create the key. Read-only connections can use the five read tools only.",
    },
    {
      q: "Where can I learn more?",
      a: "See the [help center](/help) for setup guides, and our post on [connecting AI assistants with MCP](/blog/connect-ai-assistants-to-your-task-list-with-mcp) for example prompts.",
    },
  ],
};

export default page;
