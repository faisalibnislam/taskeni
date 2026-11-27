---
title: Import tasks from a CSV file
description: Bring tasks from any tool or spreadsheet into a Taskeni board with a CSV file, see which columns are read, and export one board or every task to CSV.
order: 6
---

Any tool that exports a spreadsheet can bring its tasks into Taskeni. Each import goes into one board.

1. Export your tasks from the other tool as CSV.
2. In Taskeni, open the board you want the tasks on.
3. Open the board settings menu (the sliders button in the board header) → **Import CSV**.
4. Choose the file.
5. Taskeni matches columns by name and shows how many tasks it found and which columns it ignored. Click **Import tasks**.

Right after an import, the confirmation message has an **Undo** button.

## Columns Taskeni reads

- A title column named **Title**, **Name**, or **Task**. This one is required.
- The list (or a status column), start and due dates, a due time, assignees, labels, priority, and a description.

Assignees are matched to people in your workspace, and labels to the board's labels.

Coming from Trello? The Trello importer also brings checklists and archived cards. See [Import a Trello board](/help/getting-started/import-from-trello).

## Export tasks to CSV

- To export one board, open its settings menu → **Export CSV**.
- To export every task you can see in the workspace, go to **Settings → Data & Trash → Spreadsheets → Export CSV**.

The file opens in Excel, Numbers, or Google Sheets. It includes each task's key, title, board, list, status, assignees, labels, priority, dates, estimate, time tracked, description, and custom fields.

For a full copy of a workspace, use **Settings → Data & Trash → Download a copy (JSON)**. See [Export your data](/help/account-and-security/export-your-data).
