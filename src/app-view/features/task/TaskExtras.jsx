/*
 * Task drawer additions:
 *   - TaskMarkdown: descriptions and comments rendered as safe Markdown (links, lists, checkboxes,
 *     code), with task keys (TSK-12) and @mentions linked;
 *   - CommentComposer: @mention picker (only people who can see the board), ⌘↩ to post, and
 *     pasted screenshots attach to the task;
 *   - TaskExtras: "someone just updated this" notice, linked pull requests, who's here now,
 *     and Keni AI (catch me up, suggest steps) when Keni AI is on for the workspace.
 */
import { useEffect, useRef, useState } from 'react';
import { useQuery } from 'convex/react';
import { api } from '../../../../convex/_generated/api';
import { DS } from '@/ds';
import { Markdown, toggleTaskInSource } from '@/shared/markdown';
import { addSteps, openTaskId } from '../ops';
import { PresenceFaces } from '../Presence';
import { errorText } from '../ui';
import { keniRun, thinkingWhile } from '../assistant/motion';
import { AlsoOn } from './AlsoOn';
import { ClientApproval } from './ClientApproval';

function boardPeople(app, t) {
  const S = app.S;
  const b = S.boards[t.boardId];
  const ws = S.workspaces[b ? b.wsId : S.currentWorkspaceId];
  const ids = b && b.visibility === 'private' ? b.memberIds : ws ? ws.memberIds : [];
  return ids.map((id) => S.users[id]).filter((u) => u && !u.deleted);
}

/** Markdown for task text. In-app links (task keys) navigate without reloading. */
export function TaskMarkdown({ v, text, compact, editable }) {
  const app = v && v.ctrl;
  if (!app) return text;
  const S = app.S;
  const tid = openTaskId(app);
  const t = tid && S.tasks[tid];
  const byKey = {};
  for (const x of Object.values(S.tasks)) byKey[x.key] = x;
  const resolveTaskKey = (key) => {
    const x = byKey[key];
    return x && S.boards[x.boardId] ? { href: '/b/' + x.boardId + '/t/' + x.id, title: x.title + ' · ' + S.boards[x.boardId].name } : null;
  };
  const names = t ? boardPeople(app, t).map((u) => u.name.split(' ')[0]) : [];
  const onToggleTask = editable && t ? (line, checked) => app.patchTask(t.id, { description: toggleTaskInSource(t.description || '', line, checked) }, null) : undefined;
  return (
    <div onClick={(e) => {
      const a = e.target.closest && e.target.closest('a[href^="/"]');
      if (!a) return;
      e.preventDefault();
      e.stopPropagation();
      app.go(a.getAttribute('href'));
    }}>
      <Markdown text={text} resolveTaskKey={resolveTaskKey} mentionNames={names} onToggleTask={onToggleTask} compact={compact} />
    </div>
  );
}

const screenshotName = (f) => {
  if (f.name && f.name !== 'image.png') return f;
  const d = new Date();
  const p = (n) => String(n).padStart(2, '0');
  const name = 'Screenshot ' + d.getFullYear() + '-' + p(d.getMonth() + 1) + '-' + p(d.getDate()) + ' at ' + p(d.getHours()) + '.' + p(d.getMinutes()) + '.' + p(d.getSeconds()) + '.png';
  return new File([f], name, { type: f.type || 'image/png' });
};

export function CommentComposer({ v }) {
  const app = v.ctrl;
  const tid = openTaskId(app);
  const t = tid && app.S.tasks[tid];
  const ref = useRef(null);
  const [menu, setMenu] = useState(null); // { start, query, index }
  if (!t) return null;
  const value = (v.ui && v.ui.newComment) || '';
  const me = app.S.session.userId;
  const people = boardPeople(app, t).filter((u) => u.id !== me);
  const q = menu ? menu.query.toLowerCase() : '';
  const matches = menu ? people.filter((u) => u.name.toLowerCase().split(/\s+/).some((w) => w.startsWith(q))).concat(people.filter((u) => !u.name.toLowerCase().split(/\s+/).some((w) => w.startsWith(q)) && u.name.toLowerCase().includes(q))).slice(0, 6) : [];

  const sync = (text, caret) => {
    const before = text.slice(0, caret);
    const m = /(^|[\s(])@([\p{L}\p{N}._-]{0,24})$/u.exec(before);
    setMenu(m ? { start: caret - m[2].length - 1, query: m[2], index: 0 } : null);
  };
  const pick = (u) => {
    const first = u.name.split(' ')[0];
    const el = ref.current && ref.current.querySelector('textarea');
    const caret = el ? el.selectionStart : value.length;
    const next = value.slice(0, menu.start) + '@' + first + ' ' + value.slice(caret);
    app.setUI({ newComment: next });
    setMenu(null);
    requestAnimationFrame(() => { if (el) { el.focus(); const pos = menu.start + first.length + 2; el.setSelectionRange(pos, pos); } });
  };
  const onKeyDown = (e) => {
    if (menu && matches.length) {
      if (e.key === 'ArrowDown') { e.preventDefault(); setMenu({ ...menu, index: (menu.index + 1) % matches.length }); return; }
      if (e.key === 'ArrowUp') { e.preventDefault(); setMenu({ ...menu, index: (menu.index - 1 + matches.length) % matches.length }); return; }
      if (e.key === 'Enter' || e.key === 'Tab') { e.preventDefault(); pick(matches[menu.index]); return; }
    }
    if (menu && e.key === 'Escape') { e.preventDefault(); e.stopPropagation(); setMenu(null); return; }
    if ((e.metaKey || e.ctrlKey) && e.key === 'Enter') { e.preventDefault(); app.postComment(t); }
  };
  const onPaste = (e) => {
    const files = Array.from((e.clipboardData && e.clipboardData.files) || []);
    if (!files.length) return;
    e.preventDefault();
    e.stopPropagation();
    app.uploadFiles(t, files.map(screenshotName));
    app.pushToast({ title: files.length > 1 ? files.length + ' files attaching…' : 'Attaching ' + screenshotName(files[0]).name });
  };
  return (
    <div style={{ display: 'flex', gap: 12, marginTop: 20 }}>
      <DS.Avatar name={v.task.meName} src={v.task.meSrc} color={v.task.meColor} size="sm" />
      <div ref={ref} style={{ position: 'relative', flex: 1, minWidth: 0 }} onKeyDownCapture={onKeyDown} onPaste={onPaste}>
        <DS.Textarea
          value={value}
          rows={3}
          placeholder="Write a comment… Markdown works: **bold**, lists, `code`, links"
          onChange={(e) => { app.setUI({ newComment: e.target.value }); sync(e.target.value, e.target.selectionStart); }}
          hint="Type @ to mention someone · paste a screenshot to attach it · ⌘↩ to post"
        />
        {menu && matches.length ? (
          <DS.Floating anchorRef={ref} open side="top" className="">
            <DS.MentionSuggest query="" people={matches.map((u) => ({ id: u.id, name: u.name, color: u.color, src: u.avatar || null, role: u.title || '' }))} activeIndex={menu.index} onPick={(p) => pick(people.find((u) => u.id === p.id))} />
          </DS.Floating>
        ) : null}
        <div style={{ display: 'flex', gap: 8, marginTop: 8 }}>
          <DS.Button variant="primary" size="sm" disabled={!value.trim()} onClick={() => app.postComment(t)}>Comment</DS.Button>
        </div>
      </div>
    </div>
  );
}

function PullRequests({ t }) {
  const prs = t.prs || [];
  if (!prs.length) return null;
  const tone = { merged: 'lavender', open: 'teal', draft: 'gray', closed: 'gray' };
  return (
    <div>
      <div style={{ font: 'var(--type-label)', color: 'var(--text-secondary)', marginBottom: 12 }}>Pull requests</div>
      <div style={{ display: 'flex', flexDirection: 'column', gap: 8 }}>
        {prs.map((p) => (
          <a key={p.repo + p.number} href={p.url} target="_blank" rel="noopener noreferrer" style={{ display: 'flex', alignItems: 'center', gap: 8, padding: '8px 12px', borderRadius: 'var(--radius-lg)', border: '1px solid var(--border-subtle)', color: 'var(--text-primary)', textDecoration: 'none', font: 'var(--type-body-sm)' }}>
            <DS.Icon name="git-pull-request" size={15} color="var(--text-tertiary)" />
            <span style={{ flex: 1, minWidth: 0, whiteSpace: 'nowrap', overflow: 'hidden', textOverflow: 'ellipsis' }}>{p.title}</span>
            <span style={{ font: 'var(--type-meta)', color: 'var(--text-tertiary)' }}>{p.repo}#{p.number}</span>
            <DS.Tag size="sm" tone={tone[p.state] || 'gray'}>{p.state}</DS.Tag>
          </a>
        ))}
      </div>
    </div>
  );
}

function AiHelpers({ app, t }) {
  const wsId = app.S.currentWorkspaceId;
  const [hour] = useState(() => Math.floor(Date.now() / 3600e3) * 3600e3);
  const ai = useQuery(api.ai.status, wsId ? { wsId, now: hour } : 'skip');
  const [busy, setBusy] = useState(null);
  const [summary, setSummary] = useState(null);
  const [steps, setSteps] = useState(null);
  if (!ai || !ai.configured || !ai.enabled) return null;
  const convex = app.props.api.convex;
  const catchUp = async () => {
    setBusy('catchup');
    const since = (app.S.prefs.seen && app.S.prefs.seen[t.id]) || Date.now() - 7 * 86400e3;
    try { setSummary(await keniRun(() => convex.action(api.ai.catchUpTask, { wsId, taskId: t.id, since }))); }
    catch (err) { app.pushToast({ tone: 'error', title: "Couldn't summarise", description: errorText(err) }); }
    finally { setBusy(null); }
  };
  const suggest = async () => {
    setBusy('steps');
    try { const r = await keniRun(() => convex.action(api.ai.breakdown, { wsId, taskId: t.id })); setSteps(r.steps.map((text) => ({ text, on: true }))); }
    catch (err) { app.pushToast({ tone: 'error', title: "Couldn't suggest steps", description: errorText(err) }); }
    finally { setBusy(null); }
  };
  const add = (asSubtasks) => {
    const chosen = steps.filter((s) => s.on && s.text.trim()).map((s) => s.text.trim());
    if (!chosen.length) return;
    addSteps(app, t.id, chosen, asSubtasks);
    setSteps(null);
  };
  const jump = (ref) => {
    const el = document.getElementById('c-' + ref);
    if (el) { el.scrollIntoView({ behavior: 'smooth', block: 'center' }); el.animate?.([{ background: 'var(--surface-accent-subtle)' }, { background: 'transparent' }], { duration: 1600 }); }
    else app.setUI({ taskTab: 'activity' });
  };
  return (
    <div style={{ display: 'flex', flexDirection: 'column', gap: 12 }}>
      <div style={{ display: 'flex', gap: 8, flexWrap: 'wrap' }}>
        <DS.Button variant="keni" size="sm" iconLeft="keni-ai" disabled={!!busy} {...thinkingWhile(busy === 'catchup')} onClick={catchUp}>{busy === 'catchup' ? 'Keni AI is reading…' : 'Catch me up'}</DS.Button>
        <DS.Button variant="keni" size="sm" iconLeft="keni-ai" disabled={!!busy} {...thinkingWhile(busy === 'steps')} onClick={suggest}>{busy === 'steps' ? 'Keni AI is thinking…' : 'Suggest steps'}</DS.Button>
      </div>
      {summary ? (
        <div role="region" aria-label="Summary" style={{ padding: 12, borderRadius: 'var(--radius-lg)', background: 'var(--surface-subtle)', border: '1px solid var(--border-subtle)' }}>
          <div style={{ display: 'flex', alignItems: 'center', gap: 8, marginBottom: 8 }}>
            <span style={{ font: 'var(--type-label)', color: 'var(--text-secondary)', flex: 1 }}>{summary.newCount ? 'Since you last looked (' + summary.newCount + ' updates)' : 'Where this stands'}</span>
            <DS.IconButton icon="x" label="Close summary" size="sm" variant="subtle" onClick={() => setSummary(null)} />
          </div>
          {summary.points.length ? (
            <ul style={{ margin: 0, paddingLeft: 20, display: 'flex', flexDirection: 'column', gap: 4, font: 'var(--type-body-sm)', color: 'var(--text-primary)' }}>
              {summary.points.map((p, i) => (
                <li key={i}>{p.text} {p.refs.slice(0, 3).map((r, j) => <button key={r} type="button" onClick={() => jump(r)} style={{ border: 'none', background: 'none', padding: 0, color: 'var(--text-tertiary)', textDecoration: 'underline', cursor: 'pointer', font: 'var(--type-meta)' }}>[{j + 1}]</button>)}</li>
              ))}
            </ul>
          ) : <p style={{ margin: 0, font: 'var(--type-body-sm)', color: 'var(--text-secondary)' }}>Nothing new to summarise.</p>}
          <p style={{ margin: '8px 0 0', font: 'var(--type-meta)', color: 'var(--text-tertiary)' }}>Keni AI summary. Each point links to the comment or change it came from.</p>
        </div>
      ) : null}
      {steps ? (
        <div role="region" aria-label="Suggested steps" style={{ padding: 12, borderRadius: 'var(--radius-lg)', background: 'var(--surface-subtle)', border: '1px solid var(--border-subtle)' }}>
          <div style={{ font: 'var(--type-label)', color: 'var(--text-secondary)', marginBottom: 8 }}>Suggested steps. Edit or untick them, then add.</div>
          <div style={{ display: 'flex', flexDirection: 'column', gap: 8 }}>
            {steps.map((s, i) => (
              <div key={i} style={{ display: 'flex', gap: 8, alignItems: 'center' }}>
                <DS.Checkbox checked={s.on} label="" size="sm" onChange={() => setSteps(steps.map((x, j) => (j === i ? { ...x, on: !x.on } : x)))} />
                <input aria-label={'Step ' + (i + 1)} value={s.text} onChange={(e) => setSteps(steps.map((x, j) => (j === i ? { ...x, text: e.target.value } : x)))} style={{ flex: 1, minWidth: 0, border: 'none', borderBottom: '1px solid var(--border-subtle)', background: 'transparent', padding: '4px 0', font: 'var(--type-body-sm)', color: 'var(--text-primary)' }} />
              </div>
            ))}
          </div>
          <div style={{ display: 'flex', gap: 8, marginTop: 12, flexWrap: 'wrap' }}>
            <DS.Button variant="primary" size="sm" onClick={() => add(false)}>Add to checklist</DS.Button>
            <DS.Button variant="secondary" size="sm" onClick={() => add(true)}>Add as subtasks</DS.Button>
            <DS.Button variant="subtle" size="sm" onClick={() => setSteps(null)}>Discard</DS.Button>
          </div>
        </div>
      ) : null}
    </div>
  );
}

export function TaskExtras({ v }) {
  const app = v.ctrl;
  const tid = app && openTaskId(app);
  const t = tid && app.S.tasks[tid];
  // Remember when I last looked, for "Catch me up".
  useEffect(() => {
    if (!t) return undefined;
    return () => app.markSeen(t.id);
  }, [app, t && t.id]); // eslint-disable-line react-hooks/exhaustive-deps
  if (!t) return null;
  const note = v.ui && v.ui.remoteNote && v.ui.remoteNote.taskId === t.id ? v.ui.remoteNote : null;
  return (
    <div className="tk-hide-empty tk-extras" style={{ display: 'flex', flexDirection: 'column', gap: 16 }}>
      {note ? (
        <div role="status" style={{ display: 'flex', alignItems: 'center', gap: 12, padding: '8px 12px', borderRadius: 'var(--radius-lg)', background: 'var(--surface-info-subtle, var(--surface-subtle))', border: '1px solid var(--border-subtle)', font: 'var(--type-body-sm)' }}>
          <DS.Icon name="info" size={15} color="var(--text-secondary)" />
          <span style={{ flex: 1 }}>{note.name} just updated this task. You’re seeing the latest version.</span>
          <DS.Button variant="subtle" size="sm" onClick={() => app.setUI({ remoteNote: null })}>OK</DS.Button>
        </div>
      ) : null}
      <ClientApproval app={app} t={t} />
      <div className="tk-hide-empty" style={{ display: 'flex', alignItems: 'center', gap: 12, flexWrap: 'wrap' }}><PresenceFaces app={app} room={'task:' + t.id} /></div>
      <AiHelpers key={t.id} app={app} t={t} />
    </div>
  );
}

/** Where else this task is: linked pull requests, and the boards it shows on. */
export function TaskLinks({ v }) {
  const app = v.ctrl;
  const tid = app && openTaskId(app);
  const t = tid && app.S.tasks[tid];
  if (!t) return null;
  return <><PullRequests t={t} /><AlsoOn app={app} t={t} /></>;
}
