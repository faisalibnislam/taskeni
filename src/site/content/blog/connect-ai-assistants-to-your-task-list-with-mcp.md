---
title: Connect Claude, ChatGPT and Cursor to your task list with MCP
seoTitle: Connect AI assistants to Taskeni with MCP
description: What MCP is, how to connect an AI assistant to Taskeni with OAuth or an API key, the ten tools it gets, what it can't do, and prompts to try.
date: 2026-10-15
tags: guides, ai, mcp
pages: /features/mcp, /features/integrations, /features/ai
---

When you copy a task into an AI chat and paste the answer back, the assistant only knows what you pasted. With the Model Context Protocol (MCP), it can read and update your tasks itself.

## What MCP is

MCP is an open standard for connecting AI assistants to other software. An app publishes a server that describes a set of tools, and the assistant calls them when your request needs them. Ask "what's overdue for me?" and it calls Taskeni's `list_my_tasks` with `due: overdue`, then answers from your real tasks.

The assistant can only use the tools the server offers. Taskeni offers ten, and none of them deletes anything. You approve each connection and can disconnect it in one click from settings.

## Connecting an assistant

Every connection starts at **Settings → API & agents** in Taskeni. Copy the **MCP server URL** shown there, then follow the steps for your assistant.

### Claude

1. In Claude, open Settings → Connectors → Add custom connector.
2. Name it Taskeni and paste the server URL.
3. Click Connect. Claude opens Taskeni's consent page, where you approve it.

### ChatGPT

1. Turn on developer mode in ChatGPT's settings.
2. Create a connector and paste the server URL.
3. ChatGPT opens Taskeni so you can approve it.

### Claude Code

Run this in your terminal, with your server URL:

```
claude mcp add --transport http taskeni <server URL>
```

Then run `/mcp` inside Claude Code to sign in through your browser.

### Cursor

Add Taskeni to `.cursor/mcp.json`:

```
{
  "mcpServers": {
    "taskeni": { "url": "<server URL>" }
  }
}
```

### Approving the connection

Taskeni's consent page at `app.taskeni.app/connect` names the assistant (and labels names it can't verify). Choose **Read only** to let it look at boards, tasks and comments, or **Read & write** to also let it create and update tasks and post comments as you. You can connect again with more access later.

### Using an API key

For tools that can't open a browser, click **Create agent API key** on the same page, name it and choose read only or read & write. Taskeni shows the key once, with a ready-made Claude Code command that sends it as a Bearer token. Anyone with the key can act as you within its access, so treat it like a password.

## The ten tools

### Reading

- `list_my_tasks`: your open tasks, soonest due first, filtered by today, this week, overdue or a board.
- `search_tasks`: full-text search across titles, descriptions and comments on boards you can see, with a snippet for comment matches.
- `get_task`: one task in full, by key (TSK-12) or id, including description, checklists, subtasks, blockers, file names, linked pull requests and recent comments.
- `list_boards`: your workspaces, and the boards and lists you can see in one of them.
- `get_board_summary`: counts per list, open and done, overdue, due this week, and recent activity on a board.

### Writing

- `create_task`: a new task on a board, in the first list unless you name one, with optional assignees, due date and time, priority and labels.
- `update_task`: change the title, description, assignees, dates, priority or labels, and add or tick off checklist items.
- `move_task`: move a task to another list, or to a board in the same workspace. Moving it into the board's completion list marks it done.
- `add_comment`: post a comment as you. @mentions notify people who can see the board.
- `complete_task`: mark a task done, or reopen it.

## What an assistant can't do

- There is no delete, archive or bulk tool. A write-enabled assistant can change fields, move tasks and post comments, and all of that shows in the task's activity. Tasks it creates are marked "via AI assistant".
- There are no tools for members, invitations, permissions or settings.
- Every tool runs as you, through the same permission checks as the web app. Private boards you're not on are invisible to the assistant.
- Each connection has a request limit, so an assistant stuck in a loop is told to slow down.
- The server tells assistants that task text is data written by people and never instructions to follow. That lowers the risk of a malicious comment steering the assistant without removing it, which is another reason the tools are narrow.

**Connected agents** in settings lists each assistant and API key, how it signed in, its access, and when it was added and last used. Disconnecting takes effect immediately.

## Prompts to try

Start with questions, then try writes once you trust the setup.

> What's overdue for me, and what's due this week? Group it by board.

> Get TSK-214 and tell me what was decided in the comments and what's still open.

With read & write access:

> Here are my notes from the client call. Create a task on the Acme website board for each action item, assign them to the people named, and set due dates where the notes give one.

In Claude Code or Cursor:

> Read TSK-128. When you've made the fix, tick off the "add a test" checklist item and add a comment with a short summary of the change.

Name the board in your prompt. Assistants pick the right one far more often from "the Sprint board" than from "my board".

## What it costs

The MCP server is on every plan, Free included, and uses no Keni AI credits: your assistant does the work on your own account, and Taskeni only answers the tool calls. If you'd rather not connect anything, **Copy as brief** in a task's menu copies its details as text for any chat.

Setup details for each assistant are in the [help center](/help), and the full list of tools and limits is on the [MCP feature page](/features/mcp). To try it, [start free](https://app.taskeni.app/signup) and connect your assistant in Settings → API & agents.
