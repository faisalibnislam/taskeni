# Taskeni app — UI kit

A high-fidelity recreation of the Taskeni web app, composed entirely from this design
system's components. Nothing here re-implements a primitive: every button, badge, card
and overlay comes from `window.TaskeniDesignSystem_32148e`.

Open `index.html`. The pill row at the bottom-left switches screens; ⌘K opens the
command palette anywhere.

## Screens

| File | Screen | What it demonstrates |
| --- | --- | --- |
| `Shell.jsx` | App chrome | `SideNav`, `TopBar`, `SearchField`, wordmark, shared team data |
| `BoardScreen.jsx` | Kanban board | `BoardColumn`, `TaskCard`, `Tabs`, `ViewSwitcher`, `Popover` filter, `ProgressBar`, `Toast`, a card mid-drag, skeleton loading |
| `TaskDetailScreen.jsx` | Task detail | `PropertyRow`, `EditableDescription`, `Checklist`, `CommentThread`, `AttachmentTile`, `FilePreviewOverlay`, `DatePicker` in a `Popover`, destructive `Dialog`, activity feed |
| `ViewsScreen.jsx` | List / Table / Calendar | `TaskListRow` with nesting, `DataTable` with sort + selection, `CalendarCell` week strip |
| `MobileScreen.jsx` | Mobile "My day" | 390×844 frame, roomy header, gradient featured panel, compact cards, floating `MobileNav` |

The "No access" pill shows `PermissionMessage` as a full-page state.

## Content

Tasks, people and dates are realistic development, design and marketing work for a
fictional team at Ravel Labs. Replace them wholesale — none of it is load-bearing.

## Notes

- There are no product screenshots of a real Taskeni app. These screens apply the
  visual language from the reference screenshots to task-management layouts; the
  layouts themselves are original, not recreations.
- Drag-and-drop, routing and persistence are not implemented. `TSK-263` is rendered
  with `dragging` permanently on so the lift treatment is visible.
