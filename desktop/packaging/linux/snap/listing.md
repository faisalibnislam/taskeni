# Snap Store listing for `taskeni`

Fill in at https://snapcraft.io/taskeni/listing after `snapcraft register taskeni` and the first
upload (steps: `desktop/packaging/linux/README.md`, "Snap Store").

| Field | Value |
| --- | --- |
| Title | Taskeni |
| Summary | Plan, track and finish work with your team |
| Category | Productivity (primary), Development (secondary) |
| Website | https://taskeni.app |
| Contact | https://taskeni.app/contact |
| Source code | (leave empty: proprietary) |
| Donations | (none) |
| License | Proprietary |
| Icon | `desktop/packaging/linux/icons/hicolor/512x512/apps/app.taskeni.Taskeni.png` |
| Banner (optional, 1218×240) | not made yet |
| Screenshots | the four PNGs in Blob `linux/screenshots/` (`1-board`, `2-home`, `3-task`, `4-timeline`); the same as the AppStream file |
| Video | (none) |

## Description

Taskeni is task management for teams of 3 to 50 people: development, design, marketing and
agencies. Boards, lists, tables, a calendar and a timeline show the same tasks the way each person
likes to work.

Taskeni for Linux adds what a browser tab can't:

* A tray icon with quick add, your boards and the running timer
* A shortcut that adds a task from anywhere
* Notifications for mentions, assignments and reminders while the app runs
* taskeni:// links that open straight in the app
* Works offline: recent workspaces open without a connection and edits sync later

Tasks have checklists, subtasks, dependencies, time tracking, reminders, recurring work, comments
with mentions, files and image feedback. Taskeni connects to Slack, GitHub, AI assistants through
MCP, and anything else through its REST API and webhooks.

A Taskeni account is required. The free plan has no time limit.

## Store request (forum.snapcraft.io, category "store-requests")

Title: `Auto-connect taskeni:single-instance (dbus slot)`

> Taskeni (snap `taskeni`, publisher Space Cherries LLC) declares a session-bus `dbus` slot named
> `app.taskeni.Taskeni.SingleInstance`. The app (Tauri 2, tauri-plugin-single-instance) owns that
> name so a second launch, or a `taskeni://` link opened from the browser, is handed to the running
> window instead of starting a second copy. The name is our app id under our domain (taskeni.app).
> Please allow the slot and grant auto-connection for this snap. Thank you!
