/*
 * Drawn inside the open task (TaskOpen), so it follows every change:
 *   - A task opened for something in it (openTask's focus: a comment, an activity entry,
 *     Assignees or Due date) scrolls there once it's drawn and flashes it. A shared comment link
 *     (#c-<id>) sets the same focus when the app starts (controller).
 *   - While the task is docked beside a list (Inbox, My tasks, Activities), the page leaves room
 *     for it (.tk-docked in hover.css).
 */
import { useEffect } from 'react';

export function TaskFocus({ v }) {
  const app = v && v.ctrl;
  const focus = app ? app.state.ui.taskFocus : null;
  const taskId = v && v.task && v.task.open ? v.task.id || 'open' : null;
  const docked = !!(v && v.task && v.task.docked);

  useEffect(() => {
    if (!app || !taskId) return undefined;
    if (!focus) return undefined;
    let tries = 0;
    let timer = null;
    const find = () => {
      const el = document.getElementById(focus);
      // Keep looking for up to 8 s: on a fresh load the comments arrive after the task.
      if (!el) { if (++tries < 100) timer = setTimeout(find, 80); else app.setUI({ taskFocus: null }); return; }
      el.scrollIntoView({ block: 'center' });
      el.classList.remove('tk-target');
      void el.offsetWidth; // restart the fade if it's the same element again
      el.classList.add('tk-target');
      setTimeout(() => el.classList.remove('tk-target'), 2200);
      app.setUI({ taskFocus: null });
      if (window.location.hash) history.replaceState(null, '', window.location.pathname + window.location.search);
    };
    timer = setTimeout(find, 60);
    return () => clearTimeout(timer);
  }, [app, focus, taskId]);

  useEffect(() => {
    document.documentElement.classList.toggle('tk-docked', docked);
    return () => document.documentElement.classList.remove('tk-docked');
  }, [docked]);

  return null;
}
