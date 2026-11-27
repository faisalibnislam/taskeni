import type { FeaturePage } from "../types";

const page: FeaturePage = {
  slug: "mcp",
  kind: "feature",
  nav: "MCP server",
  icon: "bot",
  title: "MCP server for Claude, ChatGPT and Cursor | Taskeni",
  metaDescription:
    "Taskeni's MCP server lets Claude, ChatGPT, Cursor and Claude Code read and update your tasks as you. Ten tools, OAuth or an API key, and none of them delete.",
  eyebrow: "MCP server",
  h1: "Your AI assistant, working from your real task list",
  intro:
    "Taskeni runs a remote MCP server, so Claude, ChatGPT, Cursor and Claude Code can read your boards and update tasks as you. You approve each connection and can end it at any time.",
  mock: "mytasks",
  highlights: [
    { title: "Works with your assistant", body: "Claude, ChatGPT, Cursor, Claude Code and other MCP clients." },
    { title: "OAuth or API key", body: "Approve in the browser, or create a key for tools that can't sign in." },
    { title: "Ten narrow tools", body: "Five read and five write. None of them delete." },
    { title: "Acts as you", body: "An assistant sees only the boards you can see." },
  ],
  sections: [
    {
      title: "What MCP does",
      body:
        "The Model Context Protocol is an open standard that lets an AI assistant use tools from other apps. Connect Taskeni and you can ask “what's due for me this week?” or “file these three bugs on the Sprint board”, and the assistant calls Taskeni directly.",
    },
    {
      title: "Connect in a minute",
      body:
        "Copy the server URL from Settings → API & agents. When an assistant connects, Taskeni asks you to approve it and choose read only or read & write.",
      bullets: [
        "In Claude, add a custom connector under Settings → Connectors.",
        "In ChatGPT, turn on developer mode and create a connector with the URL.",
        "In Claude Code, run `claude mcp add --transport http taskeni <server URL>`, then `/mcp` to sign in.",
        "In Cursor, add the URL to `.cursor/mcp.json`.",
        "Anywhere else, create an agent API key and send it as a Bearer token. The key is shown once.",
      ],
    },
    {
      title: "Ten tools, none that delete",
      body:
        "Five tools read: `list_my_tasks`, `search_tasks`, `get_task`, `list_boards` and `get_board_summary`. Five write: `create_task`, `update_task`, `move_task`, `add_comment` and `complete_task`. There is no delete, archive, bulk, member or invitation tool.",
    },
    {
      title: "Safe to connect",
      body:
        "An assistant acts as you and passes the same permission checks as the web app, so it can't see private boards you're not on. Tasks it creates say “via AI assistant” in their activity. Requests are rate-limited per connection, and the server tells assistants to treat task text as data.",
      bullets: [
        "Connected agents lists every assistant and key, with when it was added and last used.",
        "Disconnect one in a click and its access ends right away.",
      ],
    },
  ],
  related: ["ai", "integrations", "development", "tasks"],
  faq: [
    {
      q: "Is the MCP server on the Free plan?",
      a: "Yes. It's on every plan and uses no Keni AI credits, because the assistant runs on your own Claude, ChatGPT or Cursor account. See [pricing](/pricing).",
    },
    {
      q: "Can an assistant delete my tasks?",
      a: "No. The most a write-enabled assistant can do is change fields, move tasks or post comments, and all of it shows in the task's activity.",
    },
    {
      q: "Can I give an assistant read-only access?",
      a: "Yes. Choose Read only when you approve the connection or create the key. Read-only connections get the five read tools.",
    },
  ],
};

export default page;
