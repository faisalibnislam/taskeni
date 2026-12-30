# The API for other services

What another product needs to connect to a Taskeni workspace. `convex/rest.ts` lists every endpoint, including the ones made for our own apps.

- Base address: `https://<deployment>.convex.site/api/v1`, or `http://127.0.0.1:<site port>/api/v1` against a local backend.
- Send `Authorization: Bearer <token>`. A token is either a key (`tk_…`) someone makes in Settings → API & agents → REST API, or access from Connect and Allow (`mcp_at_…`, below). Both follow the same rules and limits and give the same answers.
- A token belongs to one workspace, is stored as a hash and stops working as soon as it's revoked. It can do no more than the person who made it.
- Errors look like `{ "error": { "message": "…" } }`.
- Limits per token: 300 reads and 60 writes a minute. A `429` has a `Retry-After` header.

## Connect and Allow

A service can ask for access instead of a pasted key. The person presses Connect there, picks a workspace on Taskeni's page and presses Allow. This is OAuth 2.1 for public clients.

| | Address in production |
| --- | --- |
| Discovery | `https://mcp.taskeni.app/.well-known/oauth-authorization-server` |
| Register | `https://mcp.taskeni.app/mcp/oauth/register` |
| Authorize | `https://mcp.taskeni.app/mcp/oauth/authorize` |
| Token | `https://mcp.taskeni.app/mcp/oauth/token` |
| Revoke | `https://mcp.taskeni.app/mcp/oauth/revoke` |
| `resource` | `https://mcp.taskeni.app/api/v1` |
| Issuer (`iss`) | `https://mcp.taskeni.app` |

- **`resource` is required when authorizing.** Without it, the access is for the MCP server and the API refuses it. A local backend gives its own value at `/.well-known/oauth-protected-resource/api/v1`.
- Scopes: `tasks:read` covers every `GET`. `tasks:write` adds the rest. The person can untick write, so read `scope` in the token answer to see what you got.
- Access is for the one workspace the person chose. `GET /me` says which.
- Redirects are `https`, or `http` on localhost, and must match a registered one exactly. PKCE with `S256` is required. A Cancel comes back as `error=access_denied`.
- A code works once, for a minute. Access lasts an hour. A refresh token lasts 30 days from when it was issued, and each use replaces it. Using a replaced one again ends the connection, so save the new one before you do anything else.
- The connection ends when you revoke the refresh token, when the person disconnects it in Settings, or when they leave the workspace. After that, the API answers `401`.
- Connected apps can't register push devices or read 1:1 team notes (`403`).
- Registration is limited for everyone together (100 an hour), not per address. Register once and keep the `client_id`.

## Who am I

`GET /me` answers `{ id, name, email, workspace: { id, name } }`. `id`, `name` and `email` are the person's.

## A board from a template

`GET /board-templates` lists the built-in templates: `{ templates: [{ id, name, description, lists, labels, tasks }] }`. The ids are `blank`, `sprint`, `design`, `campaign` and `general`.

`POST /boards` makes a board with the template's lists, labels and starter tasks:

```json
{ "template": "campaign", "name": "Acme launch", "reference": "client_8142" }
```

- It answers `201` with `{ id, name, description, private, reference, lists, labels, url }`.
- `reference` (optional, up to 200 characters) is your own id, such as a client's. `GET /boards?reference=client_8142` finds the boards made with it. Several boards can share one. Guests can't look boards up by reference.
- `description` and `visibility` (`workspace` or `private`) are optional. Without `visibility`, the workspace's default applies.
- Send an `Idempotency-Key` header, or `client_key` in the body. A retry with the same key within 7 days returns the board already made.
- Guests can't make boards. The starter tasks send `task.created` events.

## Time entries

`GET /time-entries?limit=100&cursor=…&since=…`

```json
{
  "entries": [
    {
      "id": "t_lx3k9a:tl_m2x8",
      "task": { "id": "t_lx3k9a", "key": "TSK-12", "title": "Homepage copy" },
      "board": { "id": "b_7hq2", "name": "Acme website" },
      "person": { "id": "k57…", "name": "Dana Reyes" },
      "minutes": 90,
      "billable": true,
      "logged_at": "2026-11-02T12:00:00.000Z",
      "version": 1793620800000
    }
  ],
  "tasks": [{ "id": "t_lx3k9a", "version": 1793620800000 }],
  "next_cursor": null
}
```

- It covers the boards the token's person can see. Guests get a `403`.
- `limit` (1 to 200) counts tasks read, not entries. A page can be empty and still have a `next_cursor`, so read on until it is `null`.
- Without `since`, it reads the whole workspace. With `since` set to the highest `version` you've seen, it reads only tasks whose time changed after that. It looks back 10 seconds further, so expect to see some entries again.
- A page holds every entry of each task in `tasks`. Drop any other entries you still hold for those tasks. A task in Trash is listed with no entries.
- `since` can't tell you about a task that was deleted for good, or one that moved to a board the person can't see. Webhooks do report those, and so does a full read, so run one now and then.
- `logged_at` is when the time was logged. Taskeni doesn't store a start and an end.
- Changing a task's title or a board's name doesn't raise `version`.

## Client approval

A task can wait for a client's approval. People ask for it in the app or a service asks by API. Another service shows the request to the client and sends the answer back.

| Request | What it does |
| --- | --- |
| `GET /approvals?cursor=…` | `{ approvals: […], next_cursor }`: every request that's waiting, for catching up on missed events |
| `POST /tasks/:task/approval` with `{ message? }` | Asks (`201`). `409` if the task is already waiting |
| `DELETE /tasks/:task/approval` | Withdraws the request |
| `POST /tasks/:task/approval/answer` with `{ approval, answer, name?, comment? }` | Records the client's answer |

`:task` is a task's id or its key, such as `TSK-12`. Each approval, here and in the `task.approval` event, looks like this:

```json
{
  "task": { "id": "t_lx3k9a", "key": "TSK-12", "title": "Homepage copy", "due_date": "2026-11-09" },
  "board": { "id": "b_7hq2", "name": "Acme website" },
  "approval": {
    "id": "ap_m2x9",
    "state": "waiting",
    "message": "The homepage is ready to look at.",
    "requested_by": "Dana Reyes",
    "requested_at": "2026-11-02T12:00:00.000Z",
    "answered_by": null,
    "answered_at": null
  }
}
```

- This is all a client may see. It never has the description, checklists, comments, files, custom fields or time. Don't show a client other endpoints or events: `comment.created` holds internal comments, and `data.task` in the task events holds the description.
- `state` is `waiting`, `approved`, `changes_requested` or, in events only, `cancelled`. A request is cancelled when it's withdrawn, when its task or board is deleted, or when the task moves to a board the token's person can't see.
- When answering, `approval` is the request's `id` and `answer` is `approved` or `changes_requested`. Each request gets a new `id`. Answering one that was withdrawn or replaced gives a `409`.
- The answer is posted on the task as a comment by the token's person, for example "Jo Smith (client) asked for changes." followed by `comment`. The person who asked, the assignees and the followers get a notification.
- Sending the same answer again changes nothing and adds no second comment.
- Someone on the team can also record the answer by hand in the app. That sends the event but adds no comment.
- Guests can't ask, answer or list.

## Webhooks

| Request | What it does |
| --- | --- |
| `GET /webhooks` | `{ webhooks: [{ id, url, events, active, created_at }], events: [every event name] }` |
| `POST /webhooks` with `{ url, events }` | Adds one. The answer (`201`) also has `secret`, which is shown only this once |
| `DELETE /webhooks/:id` | Removes one |

A token sees and removes only webhooks it added; any other id gets a `404`. Adding one needs a write token made by an owner or admin. It hears about boards that person can see. It stops when they lose the role, and it's deleted when the token is revoked. A connected app's webhooks work the same way and go quiet when it's disconnected. A workspace can have 10 webhooks in all.

Each event is a `POST` with this header:

```
Taskeni-Signature: t=<unix seconds>,v1=<hex HMAC-SHA256 of "<t>.<raw body>" with the secret>
```

```json
{
  "id": "evt_m2x9k1",
  "type": "time.changed",
  "created_at": "2026-11-02T12:00:00.000Z",
  "version": 1793620800000,
  "workspace_id": "ws_4kd9",
  "source": "app",
  "actor": { "id": "k57…", "name": "Dana Reyes" },
  "data": { "entries": [{ "change": "added", "id": "t_lx3k9a:tl_m2x8", "…": "the rest of the time entry, as above" }] }
}
```

- Any answer other than a 2xx is tried again after 1 minute, 5 minutes, 30 minutes, 2 hours and 12 hours. The body stays the same, `id` included. The signature is made again each time.
- `version` only goes up for a task. If you already hold a higher one for that task or time entry, drop the event. Events can arrive out of order.
- Events: `task.created`, `task.updated`, `task.moved`, `task.completed`, `task.reopened`, `task.deleted`, `comment.created`, `time.changed` and `task.approval`. The test event from Settings, `ping`, has no `version`.

`time.changed` covers what one save did, up to 200 entries; a bigger save sends several events. `change` is one of:

- `added`: new time. Also sent when a task comes back from Trash.
- `changed`: different minutes, person, date or billable mark. Also sent for every entry of a task that moves to another board.
- `removed`: the entry was deleted, or its task or board was. The entry is given as it last was.

`task.approval` is sent when approval is asked for, answered or cancelled, and when a waiting task moves to another board. Its `data` is described under Client approval.
