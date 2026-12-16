/*
 * Keni AI (⌘J / Ctrl+J, or the Keni AI button in the top bar): a panel docked beside the page,
 * like a split view. Wide windows: a resizable column (sidebar · main · Keni AI) that can expand
 * over the main area; narrower windows: an overlay on the right that doesn't dim the page;
 * phones: a full-screen sheet. Where it is and how wide comes from ./dock.js.
 *
 * Chats are saved on the server (convex/assistant.ts), private to the person, per workspace, and
 * Keni AI remembers the recent messages of a chat. Each answer can propose changes; nothing
 * changes until Apply, and the accepted changes are one batch with one Undo where Undo is
 * possible (./apply.js). What happened to each change is saved with the answer.
 */
import { Fragment, useCallback, useEffect, useMemo, useRef, useState } from 'react';
import { useAction, usePaginatedQuery, useQuery } from 'convex/react';
import { api } from '../../../../convex/_generated/api';
import { DS } from '@/ds';
import { errorText, Note } from '../ui';
import { keyLabel } from '../keys';
import { applyChanges, coversUndo } from './apply';
import { KeniLive, keniReact, keniRun, thinkingWhile } from './motion';
import { DOCK_MIN_WINDOW, keniDock, MAX_WIDTH, MIN_WIDTH, useKeniDock } from './dock';
import { chatStamp, dayDivider, msgTime, sameDay } from './chatTime';
import { COMPACT_MAX } from '@/shared/layout';

const EXAMPLES = ['What’s overdue for me this week?', 'Move everything tagged launch to next Monday', 'Set up a board for our product launch'];

const fmtCredits = (n) => (n < 0.1 ? 'less than 0.1 Keni AI credits' : (Math.round(n * 10) / 10) + (n === 1 ? ' Keni AI credit' : ' Keni AI credits'));
const STATE_TAG = {
  applied: { tone: 'leaf', label: 'Applied' },
  undone: { tone: 'gray', label: 'Undone' },
  dismissed: { tone: 'gray', label: 'Not applied' },
  skipped: { tone: 'amber', label: 'Skipped' },
  failed: { tone: 'danger', label: 'Failed' },
};

/* The chat each workspace had open, remembered in this browser. */
const threadKey = (wsId) => 'tk:keni-thread:' + wsId;
function lastThread(wsId) { try { return localStorage.getItem(threadKey(wsId)) || null; } catch { return null; } }
function rememberThread(wsId, id) { try { if (id) localStorage.setItem(threadKey(wsId), id); else localStorage.removeItem(threadKey(wsId)); } catch { /* private mode */ } }
const drafts = new Map(); // unsent text per workspace, while the app is open
// Per answer, while the app is open (they outlive the panel closing): the batch's Undo id, and
// share links just created (shown once; never saved).
const undoIds = new Map();
const linksFor = new Map();

/** The panel's place in the app shell (generated/ShowApp.jsx), or nothing while it's closed. */
export function KeniDock({ app }) {
  const dock = useKeniDock();
  const wsId = app.S && app.S.currentWorkspaceId;
  if (!dock.open || !wsId) return null;
  return <KeniPanel key={wsId} app={app} dock={dock} wsId={wsId} />;
}

function KeniPanel({ app, dock, wsId }) {
  const w = app.state.w;
  const mode = w < COMPACT_MAX ? 'sheet' : dock.expanded ? 'full' : w < DOCK_MIN_WINDOW ? 'overlay' : 'docked';
  const width = mode === 'docked' ? Math.max(MIN_WIDTH, Math.min(dock.width, w - 700)) : Math.min(dock.width, w - 24);
  const [now] = useState(() => Date.now());
  const status = useQuery(api.ai.status, { wsId, now });
  const convex = app.props && app.props.api && app.props.api.convex;
  const ask = useAction(api.assistant.ask);

  const [chosenThread, setThreadIdRaw] = useState(() => lastThread(wsId));
  const setThreadId = useCallback((id) => { setThreadIdRaw(id); rememberThread(wsId, id); }, [wsId]);
  const threads = usePaginatedQuery(api.assistant.threads, status && status.configured ? { wsId } : 'skip', { initialNumItems: 20 });
  const current = threads.results.find((t) => t.id === chosenThread) || null;
  // A remembered chat that's gone (deleted on another device) means a fresh one.
  const threadId = chosenThread && threads.status === 'Exhausted' && !current ? null : chosenThread;
  const msgs = usePaginatedQuery(api.assistant.messages, threadId ? { threadId } : 'skip', { initialNumItems: 30 });

  const [q, setQState] = useState(() => dock.question || drafts.get(wsId) || '');
  // Opened again with a question ("Ask Keni AI about this"): it replaces the draft.
  const [seenFocus, setSeenFocus] = useState(dock.focus);
  if (dock.focus !== seenFocus) {
    setSeenFocus(dock.focus);
    if (dock.question) { drafts.set(wsId, dock.question); setQState(dock.question); }
  }
  const setQ = (v) => { drafts.set(wsId, v); setQState(v); };
  const [pending, setPending] = useState(null); // { question, messageId }
  const [error, setError] = useState('');
  const [picked, setPicked] = useState({}); // messageId → array of chosen indexes
  const [applying, setApplying] = useState(null);
  const [, bump] = useState(0);
  const [renaming, setRenaming] = useState(null);
  const [confirmDelete, setConfirmDelete] = useState(false);
  const inputRef = useRef(null);
  const logRef = useRef(null);
  const ready = !!(status && status.configured && status.enabled && !status.exhausted);

  const messages = useMemo(() => msgs.results.slice().reverse(), [msgs.results]);
  const lastId = messages.length ? messages[messages.length - 1].id : null;
  const busy = !!pending && !pending.messageId;
  const showPending = pending && !(pending.messageId && messages.some((m) => m.id === pending.messageId));

  // Opened by ⌘J, the button, or "Ask Keni AI about this": take the question and focus the input.
  useEffect(() => {
    if (!dock.focus) return undefined;
    const t = setTimeout(() => inputRef.current && inputRef.current.querySelector('textarea')?.focus(), 30);
    return () => clearTimeout(t);
  }, [dock.focus]);
  // Keni AI waves when the panel opens.
  useEffect(() => { const t = setTimeout(() => keniReact('hi'), 120); return () => clearTimeout(t); }, []);
  // Newest message in view.
  useEffect(() => { const el = logRef.current; if (el) el.scrollTop = el.scrollHeight; }, [lastId, showPending, threadId]);

  const setStates = useCallback((messageId, updates) => {
    if (!convex || !updates.length) return Promise.resolve();
    return convex.mutation(api.assistant.setChangeStates, { messageId, updates }).catch(() => {});
  }, [convex]);

  const submit = async (text) => {
    const question = (text ?? q).trim();
    if (!question || busy || !ready) return;
    setError('');
    setPending({ question, messageId: null });
    setQ('');
    try {
      const r = await keniRun(() => ask({ wsId, question, threadId: threadId || null }));
      if (r.threadId !== threadId) setThreadId(r.threadId);
      if (r.declined) keniReact('no');
      setPending({ question, messageId: r.messageId });
    } catch (err) {
      setPending(null);
      setQ(question);
      const msg = errorText(err);
      setError(msg);
      if (/isn’t available any more/.test(msg)) setThreadId(null);
    }
  };

  const newChat = () => {
    setThreadId(null); setPending(null); setError(''); setRenaming(null); setConfirmDelete(false);
    setTimeout(() => inputRef.current && inputRef.current.querySelector('textarea')?.focus(), 30);
  };

  /* ── proposed changes ── */
  const proposedOf = (m) => m.changes.map((c, i) => (c.state === 'proposed' ? i : -1)).filter((i) => i >= 0);
  const chosenOf = (m) => picked[m.id] || proposedOf(m);
  const toggle = (m, i) => {
    const on = new Set(chosenOf(m));
    const proposed = new Set(proposedOf(m));
    const stack = [i];
    if (on.has(i)) {
      // Unticking something also unticks what needs it.
      while (stack.length) { const x = stack.pop(); on.delete(x); m.changes.forEach((c, j) => { if (on.has(j) && (c.deps || []).includes(x)) stack.push(j); }); }
    } else {
      // Ticking something also ticks what it needs.
      while (stack.length) { const x = stack.pop(); if (!proposed.has(x) || on.has(x)) continue; on.add(x); (m.changes[x].deps || []).forEach((d) => stack.push(d)); }
    }
    setPicked((p) => ({ ...p, [m.id]: Array.from(on).sort((a, b) => a - b) }));
  };
  const apply = async (m) => {
    const chosen = chosenOf(m);
    if (!chosen.length || applying) return;
    setApplying(m.id);
    try {
      const plain = m.changes.map(({ state, stateNote, ...c }) => (void state, void stateNote, c));
      const r = await applyChanges(app, plain, {
        selected: chosen,
        onUndone: (idx) => setStates(m.id, idx.map((index) => ({ index, state: 'undone' }))),
      });
      const open = new Set(proposedOf(m));
      await setStates(m.id, r.results.map((x, index) => (x && open.has(index) ? { index, state: x.state, ...(x.note ? { note: x.note } : {}) } : null)).filter(Boolean));
      if (r.links.length) linksFor.set(m.id, r.links);
      if (r.undoId) undoIds.set(m.id, r.undoId);
      bump((n) => n + 1);
      keniReact(r.results.some((x) => x && x.state === 'failed') ? 'no' : 'ok');
    } finally {
      setApplying(null);
    }
  };
  const discard = (m) => setStates(m.id, proposedOf(m).map((index) => ({ index, state: 'dismissed' })));

  /* ── chat actions ── */
  const saveRename = async () => {
    const title = (renaming || '').trim();
    if (!title || !current || !convex) { setRenaming(null); return; }
    try { await convex.mutation(api.assistant.renameThread, { threadId: current.id, title }); } catch (err) { app.pushToast({ tone: 'error', title: 'Couldn’t rename the chat', description: errorText(err) }); }
    setRenaming(null);
  };
  const deleteChat = async () => {
    if (!current || !convex) return;
    const id = current.id;
    setConfirmDelete(false);
    newChat();
    try { await convex.mutation(api.assistant.deleteThread, { threadId: id }); app.pushToast({ title: 'Chat deleted' }); } catch (err) { app.pushToast({ tone: 'error', title: 'Couldn’t delete the chat', description: errorText(err) }); }
  };
  const openSettings = () => {
    keniDock.setExpanded(false);
    app.go('/settings/ai');
    setTimeout(() => document.getElementById('keni-ai-settings')?.scrollIntoView({ block: 'start', behavior: 'smooth' }), 200);
  };

  const onKeyDown = (e) => {
    if (e.key !== 'Escape' || e.defaultPrevented || e.nativeEvent.isComposing) return;
    if (e.target && e.target.closest && e.target.closest('[role="menu"]')) return;
    e.preventDefault();
    e.stopPropagation();
    if (renaming !== null) { setRenaming(null); return; }
    if (confirmDelete) { setConfirmDelete(false); return; }
    keniDock.close();
  };

  /* ── resizing (drag the left edge, or arrow keys on it) ── */
  const onResizeDown = (e) => {
    if (e.button !== 0) return;
    e.preventDefault();
    const startX = e.clientX;
    const startW = width;
    const move = (ev) => keniDock.setWidth(startW + (startX - ev.clientX));
    const up = () => { window.removeEventListener('pointermove', move); window.removeEventListener('pointerup', up); document.body.style.cursor = ''; };
    window.addEventListener('pointermove', move);
    window.addEventListener('pointerup', up);
    document.body.style.cursor = 'col-resize';
  };
  const onResizeKey = (e) => {
    if (e.key === 'ArrowLeft') { e.preventDefault(); keniDock.setWidth(width + 24); }
    if (e.key === 'ArrowRight') { e.preventDefault(); keniDock.setWidth(width - 24); }
  };

  /* ── header ── */
  const menuItems = [
    { label: 'New chat', icon: 'plus', run: newChat },
    ...(threads.results.length ? [{ separator: true }, { section: 'Recent chats' }] : []),
    ...threads.results.map((t) => ({ label: t.title, shortcut: chatStamp(t.updatedAt || t.createdAt), icon: t.id === threadId ? 'check' : 'message-square', run: () => { setThreadId(t.id); setPending(null); setError(''); setConfirmDelete(false); } })),
    ...(threads.status === 'CanLoadMore' ? [{ label: 'Show more chats', icon: 'chevron-down', run: () => threads.loadMore(20) }] : []),
    ...(current ? [{ separator: true }, { label: 'Rename this chat', icon: 'pencil', run: () => setRenaming(current.title) }, { label: 'Delete this chat', icon: 'trash', tone: 'danger', run: () => setConfirmDelete(true) }] : []),
  ];
  const switcher = renaming !== null ? (
    <form onSubmit={(e) => { e.preventDefault(); saveRename(); }} style={{ display: 'flex', gap: 8, alignItems: 'center', flex: 1, minWidth: 0 }}>
      <div style={{ flex: 1, minWidth: 0 }}>
        <DS.Input aria-label="Chat name" value={renaming} autoFocus onChange={(e) => setRenaming(e.target.value)} />
      </div>
      <DS.Button type="submit" size="sm" variant="primary">Save</DS.Button>
    </form>
  ) : (
    <DS.DropdownMenu
      width={300}
      items={menuItems}
      onSelect={(it) => it.run && it.run()}
      style={{ flex: 1, minWidth: 0 }}
      trigger={(
        <button type="button" aria-haspopup="menu" className="tk-keni-switch" style={{ display: 'inline-flex', alignItems: 'center', gap: 8, maxWidth: '100%', minWidth: 0, minHeight: 32, padding: '4px 8px', border: 0, borderRadius: 'var(--radius-md)', background: 'transparent', color: 'var(--text-primary)', font: 'var(--type-label)', cursor: 'pointer' }}>
          <span style={{ overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>{current ? current.title : 'New chat'}</span>
          <DS.Icon name="chevron-down" size={14} color="var(--text-secondary)" />
          <span className="tk-sr-only">, switch chats</span>
        </button>
      )}
    />
  );
  const header = (
    <header data-tk-drag="" style={{ display: 'flex', alignItems: 'center', gap: 4, padding: '12px 12px 12px 12px', borderBottom: '1px solid var(--border-subtle)', minHeight: 56 }}>
      <KeniLive><DS.Icon name="keni-ai" size={22} /></KeniLive>
      <h2 className="tk-sr-only">Keni AI</h2>
      {switcher}
      {mode !== 'sheet' ? <DS.IconButton icon={mode === 'full' ? 'minimize-2' : 'maximize-2'} size="sm" variant="subtle" label={mode === 'full' ? 'Dock Keni AI beside the page' : 'Expand Keni AI'} aria-pressed={mode === 'full'} onClick={() => keniDock.setExpanded(mode !== 'full')} /> : null}
      <DS.IconButton icon="settings" size="sm" variant="subtle" label="Keni AI settings" onClick={openSettings} />
      <DS.IconButton icon="x" size="sm" variant="subtle" label={'Close Keni AI (' + keyLabel('mod+j') + ')'} onClick={() => keniDock.close()} />
    </header>
  );

  /* ── body ── (expanded, the conversation keeps a readable width) */
  const gutter = mode === 'full' ? 'max(16px, calc((100% - 760px) / 2))' : 16;
  let body;
  if (status === undefined) body = <div style={{ padding: 24 }}><DS.Spinner size={18} /></div>;
  else if (!status.configured) body = <div style={{ padding: 20 }}><Note>Keni AI isn’t set up on this server yet.</Note></div>;
  else {
    const empty = (!threadId && !showPending) || (threadId && msgs.status !== 'LoadingFirstPage' && !messages.length && !showPending);
    body = (
      <div ref={logRef} role="log" aria-label="Keni AI conversation" aria-busy={busy || undefined} className="tkscroll" data-cut-lines="" style={{ flex: 1, minHeight: 0, overflowY: 'auto', padding: '16px 16px 8px', paddingInline: gutter, display: 'flex', flexDirection: 'column', gap: 20 }}>
        {confirmDelete && current ? (
          <div role="alertdialog" aria-label="Delete this chat?" style={{ display: 'flex', flexWrap: 'wrap', alignItems: 'center', gap: 8, padding: '12px 12px', borderRadius: 'var(--radius-lg)', background: 'var(--surface-danger-subtle)', border: '1px solid var(--border-subtle)' }}>
            <span style={{ flex: '1 1 180px', font: 'var(--type-body-sm)', color: 'var(--text-primary)' }}>Delete “{current.title}”? Its messages go too.</span>
            <DS.Button size="sm" variant="subtle" onClick={() => setConfirmDelete(false)}>Cancel</DS.Button>
            <DS.Button size="sm" variant="destructive" onClick={deleteChat}>Delete chat</DS.Button>
          </div>
        ) : null}
        {msgs.status === 'CanLoadMore' ? <div><DS.Button size="sm" variant="subtle" iconLeft="chevron-up" onClick={() => msgs.loadMore(30)}>Earlier messages</DS.Button></div> : null}
        {empty ? (
          <div style={{ margin: 'auto 0', display: 'flex', flexDirection: 'column', gap: 12, padding: '8px 4px' }}>
            <KeniLive><DS.Icon name="keni-ai" size={40} /></KeniLive>
            <p style={{ margin: 0, font: 'var(--type-h3)', color: 'var(--text-primary)', letterSpacing: 'var(--tracking-tight)' }}>Ask Keni AI about your work</p>
            <p style={{ margin: 0, font: 'var(--type-body-sm)', color: 'var(--text-secondary)', textWrap: 'pretty' }}>Ask about the work you can see, or describe a change to tasks, boards, lists, or rules. Nothing changes until you click Apply.</p>
            {ready ? (
              <div style={{ display: 'flex', flexDirection: 'column', gap: 8, marginTop: 4 }}>
                {EXAMPLES.map((x) => (
                  <button key={x} type="button" className="tk-palette-item" onClick={() => { setQ(x); inputRef.current?.querySelector('textarea')?.focus(); }} style={{ textAlign: 'left', padding: '8px 12px', border: '1px solid var(--border-subtle)', borderRadius: 'var(--radius-md)', background: 'var(--surface-subtle)', font: 'var(--type-body-sm)', color: 'var(--text-secondary)', cursor: 'pointer' }}>{x}</button>
                ))}
              </div>
            ) : null}
          </div>
        ) : null}
        {messages.map((m, i) => {
          const prev = messages[i - 1];
          const divider = m.createdAt && (!prev || !prev.createdAt || !sameDay(prev.createdAt, m.createdAt)) ? <DayDivider at={m.createdAt} /> : null;
          const body = m.role === 'user' ? <Bubble text={m.text} /> : (
            <Answer
              m={m} chosen={chosenOf(m)} applying={applying === m.id} links={linksFor.get(m.id) || []}
              canUndo={undoIds.has(m.id) && !!app.isLatestUndo && app.isLatestUndo(undoIds.get(m.id)) && m.changes.some((c) => c.state === 'applied')}
              onToggle={(x) => toggle(m, x)} onApply={() => apply(m)} onDiscard={() => discard(m)} onUndo={() => app.undoLast()}
              onCopied={() => app.pushToast({ tone: 'success', title: 'Link copied' })}
            />
          );
          return <Fragment key={m.id}>{divider}<Timed at={m.createdAt} mine={m.role === 'user'}>{body}</Timed></Fragment>;
        })}
        {showPending ? <Bubble text={pending.question} /> : null}
        {busy ? (
          <div role="status" style={{ display: 'flex', alignItems: 'center', gap: 8, font: 'var(--type-body-sm)', color: 'var(--text-tertiary)' }}><DS.Spinner size={16} /> Looking through the work you can see…</div>
        ) : null}
        {error ? <Note tone="warning">{error}</Note> : null}
      </div>
    );
  }

  let composer = null;
  if (status && status.configured) {
    if (!status.enabled) {
      composer = (
        <div style={{ display: 'flex', flexDirection: 'column', gap: 12 }}>
          <Note>Keni AI is off for this workspace. While it’s off, nothing from this workspace is sent anywhere. {status.canManage ? 'You can turn it on in Settings → Keni AI.' : 'An owner or admin can turn it on in Settings → Keni AI.'}</Note>
          {status.canManage ? <div><DS.Button size="sm" variant="secondary" iconRight="arrow-right" onClick={openSettings}>Open workspace settings</DS.Button></div> : null}
        </div>
      );
    } else if (status.exhausted) {
      composer = <Note tone="warning">This workspace has used its Keni AI credits for the month. {status.canManage ? 'You can add a top-up, or the allowance renews on the 1st.' : 'An owner or admin can add a top-up, or the allowance renews on the 1st.'}</Note>;
    } else {
      composer = (
        <div ref={inputRef} style={{ display: 'flex', flexDirection: 'column', gap: 8 }}>
          <DS.Textarea
            aria-label="Ask Keni AI about your work, or describe a change"
            rows={2}
            value={q}
            placeholder="Ask Keni AI, or describe a change…"
            onChange={(e) => setQ(e.target.value)}
            onKeyDown={(e) => { if (e.key === 'Enter' && !e.shiftKey && !e.nativeEvent.isComposing) { e.preventDefault(); submit(); } }}
          />
          <div style={{ display: 'flex', alignItems: 'center', gap: 8, justifyContent: 'space-between' }}>
            <span style={{ font: 'var(--type-meta)', color: 'var(--text-tertiary)' }}>Enter to ask · Shift+Enter for a new line</span>
            <DS.Button variant="primary" size="sm" iconLeft="keni-ai" onClick={() => submit()} disabled={busy || !q.trim()} {...thinkingWhile(busy)}>{busy ? 'Thinking…' : 'Ask'}</DS.Button>
          </div>
        </div>
      );
    }
  }

  const card = (
    <aside
      aria-label="Keni AI"
      data-keni-panel=""
      onKeyDown={onKeyDown}
      style={{
        position: 'relative', flex: 1, minWidth: 0, minHeight: 0, display: 'flex', flexDirection: 'column',
        background: 'var(--surface-default)', overflow: 'hidden',
        borderRadius: mode === 'sheet' ? 0 : 'var(--radius-3xl)',
        boxShadow: mode === 'overlay' ? 'var(--shadow-dialog)' : mode === 'sheet' ? 'none' : 'var(--shadow-card)',
        border: mode === 'overlay' ? '1px solid var(--border-subtle)' : 'none',
      }}
    >
      {header}
      {body}
      {composer ? <div style={{ padding: '12px 16px 16px', paddingInline: mode === 'full' ? gutter : 14, borderTop: '1px solid var(--border-subtle)', background: 'var(--surface-default)' }}>{composer}</div> : null}
    </aside>
  );

  const handle = mode === 'docked' || mode === 'overlay' ? (
    <div
      role="separator" aria-orientation="vertical" aria-label="Resize Keni AI" aria-valuemin={MIN_WIDTH} aria-valuemax={MAX_WIDTH} aria-valuenow={width} tabIndex={0}
      className="tk-keni-resize" onPointerDown={onResizeDown} onKeyDown={onResizeKey}
      style={{ position: 'absolute', top: 12, bottom: 12, left: -5, width: 10, cursor: 'col-resize', zIndex: 2, touchAction: 'none' }}
    />
  ) : null;

  const wrap = {
    docked: { position: 'relative', flex: '0 0 auto', width: width + 12, padding: '12px 12px 12px 0', height: '100%', display: 'flex' },
    full: { position: 'relative', flex: '1 1 auto', minWidth: 0, padding: 12, height: '100%', display: 'flex' },
    overlay: { position: 'fixed', top: 0, right: 0, bottom: 0, zIndex: 300, width: width + 12, maxWidth: '100vw', padding: '12px 12px 12px 0', display: 'flex' },
    sheet: { position: 'fixed', inset: 0, zIndex: 300, display: 'flex' },
  }[mode];
  return (
    <div className={'tk-keni-dock tk-keni-' + mode} data-tk-drag="self" style={wrap}>
      {handle}
      {card}
    </div>
  );
}

/** "Today", "Yesterday", … between messages from different days. */
function DayDivider({ at }) {
  return (
    <div role="separator" aria-label={dayDivider(at)} style={{ display: 'flex', alignItems: 'center', gap: 12, font: 'var(--type-meta)', color: 'var(--text-tertiary)' }}>
      <span style={{ flex: 1, height: 1, background: 'var(--border-subtle)' }} />
      <span aria-hidden="true">{dayDivider(at)}</span>
      <span style={{ flex: 1, height: 1, background: 'var(--border-subtle)' }} />
    </div>
  );
}

/** A message with its time to its side, shown on hover or focus (.tk-msg in features.css); screen readers always get it. */
function Timed({ at, mine, children }) {
  const time = at ? <time className="tk-msg-time" dateTime={new Date(at).toISOString()} style={{ flex: '0 0 auto', paddingTop: 8, font: 'var(--type-meta)', color: 'var(--text-tertiary)', whiteSpace: 'nowrap' }}>{msgTime(at)}</time> : null;
  return (
    <div className="tk-msg" style={{ display: 'flex', alignItems: 'flex-start', justifyContent: mine ? 'flex-end' : 'flex-start', gap: 8 }}>
      {mine ? time : null}
      {mine ? children : <div style={{ flex: 1, minWidth: 0 }}>{children}</div>}
      {mine ? null : time}
    </div>
  );
}

function Bubble({ text }) {
  return (
    <div style={{ alignSelf: 'flex-end', maxWidth: '88%', padding: '8px 12px', borderRadius: 'var(--radius-xl)', background: 'var(--surface-muted)', font: 'var(--type-body-sm)', color: 'var(--text-primary)', whiteSpace: 'pre-wrap', overflowWrap: 'anywhere' }}>
      <span className="tk-sr-only">You asked: </span>{text}
    </div>
  );
}

function Answer({ m, chosen, applying, links, canUndo, onToggle, onApply, onDiscard, onUndo, onCopied }) {
  const proposed = m.changes.map((c, i) => [c, i]).filter(([c]) => c.state === 'proposed');
  const done = m.changes.map((c, i) => [c, i]).filter(([c]) => c.state !== 'proposed');
  const picked = chosen.filter((i) => m.changes[i] && m.changes[i].state === 'proposed');
  const notUndoable = picked.filter((i) => !coversUndo(m.changes[i])).length;
  return (
    <section aria-label="Keni AI’s answer" style={{ display: 'flex', flexDirection: 'column', gap: 12 }}>
      {m.text ? <p style={{ margin: 0, font: 'var(--type-body-sm)', color: 'var(--text-primary)', whiteSpace: 'pre-wrap', textWrap: 'pretty', overflowWrap: 'anywhere' }}>{m.text}</p> : null}
      {proposed.length ? (
        <div>
          <div style={{ font: 'var(--type-label)', color: 'var(--text-secondary)', marginBottom: 8 }}>Proposed changes</div>
          <div style={{ display: 'flex', flexDirection: 'column', gap: 8, padding: '12px 12px', borderRadius: 'var(--radius-lg)', border: '1px solid var(--border-subtle)', background: 'var(--surface-subtle)' }}>
            {proposed.map(([c, i]) => (
              <DS.Checkbox
                key={i} size="sm" label={c.line} checked={picked.includes(i)} onChange={() => onToggle(i)}
                description={c.undoable === false || !coversUndo(c) ? (c.warn || 'Undo doesn’t cover this.') : c.warn || undefined}
              />
            ))}
          </div>
          <p style={{ margin: '8px 0 0', font: 'var(--type-meta)', color: 'var(--text-tertiary)' }}>
            Nothing changes until you click Apply. {notUndoable ? (notUndoable === picked.length ? 'Undo doesn’t cover these.' : 'One Undo (' + keyLabel('mod+z') + ') reverts the rest of the batch.') : 'One Undo (' + keyLabel('mod+z') + ') reverts the whole batch.'}
          </p>
          <div style={{ display: 'flex', gap: 8, justifyContent: 'flex-end', flexWrap: 'wrap', marginTop: 8 }}>
            <DS.Button size="sm" variant="subtle" disabled={applying} onClick={onDiscard}>Discard</DS.Button>
            <DS.Button size="sm" variant="primary" iconLeft="check" loading={applying} disabled={!picked.length || applying} onClick={onApply}>{picked.length === 1 ? 'Apply 1 change' : 'Apply ' + picked.length + ' changes'}</DS.Button>
          </div>
        </div>
      ) : null}
      {done.length ? (
        <ul aria-label="Changes" style={{ listStyle: 'none', margin: 0, padding: 0, display: 'flex', flexDirection: 'column', gap: 8 }}>
          {done.map(([c, i]) => {
            const tag = STATE_TAG[c.state] || STATE_TAG.dismissed;
            return (
              <li key={i} style={{ display: 'flex', gap: 8, alignItems: 'flex-start' }}>
                <DS.Tag size="sm" tone={tag.tone} style={{ flex: '0 0 auto', marginTop: 1 }}>{tag.label}</DS.Tag>
                <span style={{ font: 'var(--type-body-sm)', color: c.state === 'applied' ? 'var(--text-primary)' : 'var(--text-secondary)' }}>
                  {c.line}
                  {c.stateNote ? <span style={{ display: 'block', font: 'var(--type-meta)', color: 'var(--text-tertiary)' }}>{c.stateNote}</span> : null}
                </span>
              </li>
            );
          })}
        </ul>
      ) : null}
      {links.map((l) => (
        <div key={l.index} style={{ display: 'flex', gap: 8, alignItems: 'center' }}>
          <code style={{ flex: 1, minWidth: 0, padding: '8px 12px', borderRadius: 'var(--radius-md)', background: 'var(--surface-muted)', border: '1px solid var(--border-subtle)', font: '12px ui-monospace, Menlo, monospace', overflowWrap: 'anywhere', userSelect: 'all' }}>{l.url}</code>
          <DS.Button size="sm" variant="secondary" iconLeft="copy" onClick={() => { if (navigator.clipboard) navigator.clipboard.writeText(l.url).catch(() => {}); onCopied(); }}>Copy</DS.Button>
        </div>
      ))}
      {canUndo ? <div><DS.Button size="sm" variant="secondary" onClick={onUndo}>Undo these changes</DS.Button></div> : null}
      {m.dropped.length ? (
        <div>
          <div style={{ font: 'var(--type-label)', color: 'var(--text-secondary)', marginBottom: 8 }}>Left out</div>
          <ul style={{ margin: 0, paddingLeft: 20, font: 'var(--type-body-sm)', color: 'var(--text-tertiary)', display: 'flex', flexDirection: 'column', gap: 4 }}>
            {m.dropped.map((d, i) => <li key={i}>{d}</li>)}
          </ul>
        </div>
      ) : null}
      {m.note ? <p style={{ margin: 0, font: 'var(--type-meta)', color: 'var(--text-tertiary)' }}>{m.note}</p> : null}
      {m.credits != null ? <p style={{ margin: 0, font: 'var(--type-meta)', color: 'var(--text-tertiary)' }}>Used {fmtCredits(m.credits)}.</p> : null}
    </section>
  );
}
