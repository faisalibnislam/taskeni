/*
 * Paste and drop files anywhere:
 *   - ⌘V an image while a task is open attaches it (named "Screenshot <date>.png");
 *   - dropping files on a board card attaches them to that card;
 *   - dropping files on a list creates a task named after the first file, with the files attached.
 * The task drawer's own drop zone and the comment box keep handling their events first.
 */
import { useEffect } from 'react';
import { openTaskId } from './ops';
import { isTypingTarget } from './keys';

function named(f) {
  if (f.name && f.name !== 'image.png') return f;
  const d = new Date();
  const p = (n) => String(n).padStart(2, '0');
  return new File([f], 'Screenshot ' + d.getFullYear() + '-' + p(d.getMonth() + 1) + '-' + p(d.getDate()) + ' at ' + p(d.getHours()) + '.' + p(d.getMinutes()) + '.' + p(d.getSeconds()) + '.png', { type: f.type || 'image/png' });
}

const hasFiles = (e) => !!(e.dataTransfer && Array.from(e.dataTransfer.types || []).includes('Files'));

export function FileDrop({ app }) {
  useEffect(() => {
    let marked = null;
    const mark = (el) => {
      if (marked === el) return;
      if (marked) marked.removeAttribute('data-tk-drop');
      marked = el;
      if (el) el.setAttribute('data-tk-drop', 'true');
    };
    const targetOf = (e) => {
      if (!e.target || !e.target.closest || e.target.closest('[role="dialog"]')) return null;
      return e.target.closest('[data-task-id]') || e.target.closest('[data-drop-list]');
    };
    const onOver = (e) => {
      if (!hasFiles(e)) return;
      const el = targetOf(e);
      if (!el) { mark(null); return; }
      e.preventDefault();
      e.dataTransfer.dropEffect = 'copy';
      mark(el);
    };
    const onLeave = (e) => { if (!e.relatedTarget) mark(null); };
    const onDrop = (e) => {
      if (!hasFiles(e) || e.defaultPrevented) { mark(null); return; }
      const el = targetOf(e);
      mark(null);
      if (!el) return;
      e.preventDefault();
      const files = Array.from(e.dataTransfer.files || []);
      if (!files.length) return;
      const S = app.S;
      const taskId = el.getAttribute('data-task-id');
      if (taskId && S.tasks[taskId]) {
        app.uploadFiles(S.tasks[taskId], files);
        app.pushToast({ title: 'Attaching ' + (files.length > 1 ? files.length + ' files' : files[0].name), description: 'To ' + S.tasks[taskId].key });
        return;
      }
      const listId = el.getAttribute('data-drop-list');
      const list = S.lists[listId];
      if (!list) return;
      const title = files[0].name.replace(/\.[^.]+$/, '') || 'New file';
      const id = app.addTask(list.boardId, list.id, title, true);
      app.touch();
      app.uploadFiles(S.tasks[id], files);
      app.pushToast({ tone: 'success', title: 'Task created from ' + files[0].name, description: S.tasks[id].key + ' in ' + list.name, actionLabel: 'Open', onAction: () => app.openTask(S.tasks[id]) });
    };
    const onPaste = (e) => {
      const tid = openTaskId(app);
      const t = tid && app.S.tasks[tid];
      if (!t || e.defaultPrevented || isTypingTarget(e.target)) return;
      const files = Array.from((e.clipboardData && e.clipboardData.files) || []);
      if (!files.length) return;
      e.preventDefault();
      const ready = files.map(named);
      app.uploadFiles(t, ready);
      app.pushToast({ title: 'Attaching ' + (ready.length > 1 ? ready.length + ' files' : ready[0].name), description: 'To ' + t.key });
    };
    document.addEventListener('dragover', onOver);
    document.addEventListener('dragleave', onLeave);
    document.addEventListener('drop', onDrop);
    document.addEventListener('paste', onPaste);
    return () => {
      document.removeEventListener('dragover', onOver);
      document.removeEventListener('dragleave', onLeave);
      document.removeEventListener('drop', onDrop);
      document.removeEventListener('paste', onPaste);
      mark(null);
    };
  }, [app]);
  return null;
}
