---
title: Connect an AI assistant with MCP
description: Connect Claude, ChatGPT, Cursor or Claude Code to the Taskeni MCP server so an assistant can read and update your tasks as you, without deleting anything.
order: 7
---

An assistant connected through Taskeni's MCP server acts as you, sees only what you can see, and can't delete anything.

1. Go to **Settings → API & agents** and copy the **MCP server URL**.
2. Add it to your assistant:
   - Claude: Settings → Connectors → Add custom connector. Name it Taskeni, paste the URL, and connect.
   - ChatGPT: turn on developer mode in ChatGPT's settings, create a connector, and paste the URL.
   - Claude Code: run `claude mcp add --transport http taskeni <MCP server URL>`, then run `/mcp` to sign in through your browser.
   - Cursor: add the server to `.cursor/mcp.json` using the snippet shown in Taskeni.
3. Taskeni opens a page that asks **Allow an agent to use Taskeni?** and lists the access the agent asked for. If the agent shows you a code, enter it there. Click **Allow** or **Deny**.

## Use an API key instead

For agents that can't sign in through a browser:

1. Click **Create agent API key**.
2. Enter a **Name** and choose **Access**: **Read only** or **Read & write**.
3. Click **Create key** and copy it. It isn't shown again.
4. Send it as `Authorization: Bearer <key>`. Taskeni shows the full Claude Code command with the header.

Read-only access is enough for questions like "what's due this week?" Choose **Read & write** only if you want the assistant to change tasks.

## What assistants can do

There are ten tools.

- Read: **List my tasks**, **Search tasks**, **Get task**, **List boards**, **Board summary**.
- Write: **Create task**, **Update task**, **Move task**, **Add comment**, **Complete task**.

## Good to know

- Every connection is listed under **Connected agents**, with when it was added and last used. Click **Disconnect** to cut one off right away.
- MCP is included on every plan.
