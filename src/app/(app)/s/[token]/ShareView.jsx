'use client';

/*
 * /s/<token> — a board's read-only client view (Pro and Business). No sign-in. Shows lists, task
 * titles, due dates, labels, checklist progress, and (if the link allows) assignee first names
 * and the board guide,
 * as a board or a list. Everything shown comes from share.publicBoard, which never returns
 * descriptions, comments, files, time logs, or private boards.
 */
import { useEffect, useState } from 'react';
import { useMutation, useQuery } from 'convex/react';
import { api } from '../../../../../convex/_generated/api';
import { DS } from '@/ds';
import { dueLabel, dueStatus, todayISO } from '@/shared/core';
import { PublicShell, Title, Lead } from '@/auth-view/PublicShell';
import { Markdown } from '@/shared/markdown';
import { GuideLegend } from '@/app-view/features/board/GuideLegend';

const VIEWS = [{ value: 'board', label: 'Board', icon: 'columns-3' }, { value: 'list', label: 'List', icon: 'list' }];
const VISITOR_KEY = 'tk-share-visitor';

/** A random id for this tab session, so a view counts once per visit. */
function visitorId() {
  try {
    let id = sessionStorage.getItem(VISITOR_KEY);
    if (!id) {
      id = Array.from(crypto.getRandomValues(new Uint8Array(12)), (b) => b.toString(16).padStart(2, '0')).join('');
      sessionStorage.setItem(VISITOR_KEY, id);
    }
    return id;
  } catch {
    return null;
  }
}

function Footer() {
  return (
    <a href="https://taskeni.app" style={{ display: 'inline-flex', alignItems: 'center', gap: 8, font: 'var(--type-meta)', color: 'var(--text-tertiary)', textDecoration: 'none' }}>
      {/* eslint-disable-next-line @next/next/no-img-element */}
      <img src="/brand/taskeni-mark.svg" alt="" width={16} height={16} style={{ display: 'block' }} />
      Made with Taskeni
    </a>
  );
}

function Meta({ t, today, showPeople }) {
  const bits = [];
  if (t.dueDate) bits.push(<DS.DueDateBadge key="due" size="sm" date={dueLabel(t.dueDate, today)} status={dueStatus(t.dueDate, today, t.done)} />);
  if (t.checklist) {
    bits.push(
      <span key="cl" title="Checklist" style={{ display: 'inline-flex', alignItems: 'center', gap: 4, font: 'var(--type-meta)', color: t.checklist.done === t.checklist.total ? 'var(--text-success, var(--text-secondary))' : 'var(--text-tertiary)' }}>
        <DS.Icon name="circle-check" size={12} />{t.checklist.done}/{t.checklist.total}
      </span>,
    );
  }
  if (showPeople && t.assignees.length) bits.push(<span key="who" style={{ font: 'var(--type-meta)', color: 'var(--text-tertiary)' }}>{t.assignees.join(', ')}</span>);
  return bits.length ? <div style={{ display: 'flex', alignItems: 'center', gap: 10, flexWrap: 'wrap' }}>{bits}</div> : null;
}

function Labels({ t }) {
  if (!t.labels.length) return null;
  return <div style={{ display: 'flex', gap: 4, flexWrap: 'wrap' }}>{t.labels.map((l, i) => <DS.Tag key={i} size="sm" tone={l.tone}>{l.name}</DS.Tag>)}</div>;
}

function Card({ t, today, showPeople }) {
  return (
    <div style={{ display: 'flex', flexDirection: 'column', gap: 8, padding: '11px 12px', borderRadius: 'var(--radius-xl)', background: 'var(--surface-default)', border: '1px solid var(--border-subtle)', boxShadow: 'var(--shadow-xs)' }}>
      <Labels t={t} />
      <div style={{ display: 'flex', gap: 6, alignItems: 'flex-start' }}>
        {t.done ? <DS.Icon name="circle-check" size={15} color="var(--text-success, var(--text-tertiary))" style={{ marginTop: 2 }} /> : null}
        <span style={{ font: 'var(--weight-medium) var(--text-sm)/1.35 var(--font-core)', color: t.done ? 'var(--text-tertiary)' : 'var(--text-primary)', overflowWrap: 'anywhere' }}>{t.title}</span>
      </div>
      <Meta t={t} today={today} showPeople={showPeople} />
    </div>
  );
}

export default function ShareView({ token }) {
  const data = useQuery(api.share.publicBoard, { token });
  const recordView = useMutation(api.share.recordView);
  const [view, setView] = useState('board');
  const [today] = useState(() => todayISO());
  const ok = data && data.status === 'ok';

  useEffect(() => {
    if (!ok) return;
    const id = visitorId();
    if (id) recordView({ token, visitor: id }).catch(() => {});
  }, [ok, token, recordView]);

  useEffect(() => {
    document.title = ok ? data.board.name + ' · Taskeni' : 'Shared board · Taskeni';
  }, [ok, data]);

  if (data === undefined) {
    return (
      <PublicShell>
        <div role="status" aria-live="polite" style={{ display: 'flex', alignItems: 'center', gap: 10 }}>
          <DS.Spinner size={18} color="var(--text-secondary)" />
          <span style={{ font: 'var(--type-body)' }}>Loading the board…</span>
        </div>
      </PublicShell>
    );
  }
  if (data.status !== 'ok') {
    return (
      <PublicShell footer={<Footer />}>
        <Title>{data.status === 'expired' ? 'This link has expired' : 'This link isn’t available'}</Title>
        <Lead style={{ marginBottom: 0 }}>
          {data.status === 'expired'
            ? 'The team that shared it has turned it off, or its time ran out. Ask them for a new link.'
            : 'The board may no longer be shared. Ask the team that sent it for a new link.'}
        </Lead>
      </PublicShell>
    );
  }

  const byList = new Map(data.lists.map((l) => [l.id, []]));
  for (const t of data.tasks) byList.get(t.listId)?.push(t);

  return (
    <main className="tk-public" style={{ minHeight: '100vh', display: 'flex', flexDirection: 'column', background: 'var(--surface-page)', color: 'var(--text-primary)' }}>
      <header style={{ display: 'flex', alignItems: 'center', gap: 12, flexWrap: 'wrap', padding: '20px clamp(16px, 4vw, 32px) 14px' }}>
        <div style={{ flex: '1 1 240px', minWidth: 0 }}>
          <div style={{ font: 'var(--type-eyebrow)', letterSpacing: 'var(--tracking-caps)', textTransform: 'uppercase', color: 'var(--text-tertiary)' }}>Shared board · read only</div>
          <h1 style={{ font: 'var(--type-title-lg, var(--type-h2))', letterSpacing: 'var(--tracking-display)', margin: '4px 0 0', overflowWrap: 'anywhere' }}>{data.board.name}</h1>
        </div>
        <DS.SegmentedControl options={data.guide ? VIEWS.concat([{ value: 'guide', label: 'Guide', icon: 'book-open' }]) : VIEWS} value={view} onChange={setView} size="sm" />
      </header>

      <div style={{ flex: 1, minHeight: 0, padding: '6px clamp(16px, 4vw, 32px) 24px' }}>
        {view === 'guide' && data.guide ? (
          <div style={{ maxWidth: 720, display: 'flex', flexDirection: 'column', gap: 20, padding: 24, borderRadius: 'var(--radius-3xl)', background: 'var(--surface-default)', border: '1px solid var(--border-subtle)' }}>
            <h2 style={{ margin: 0, font: 'var(--type-label)', color: 'var(--text-secondary)' }}>How this board works</h2>
            <Markdown text={data.guide.text} />
            <GuideLegend legend={data.guide.legend} />
          </div>
        ) : !data.lists.length ? (
          <DS.EmptyState icon="columns-3" title="Nothing here yet" description="This board has no lists yet." />
        ) : view === 'board' ? (
          <div className="tkscroll" style={{ display: 'flex', gap: 14, overflowX: 'auto', alignItems: 'flex-start', paddingBottom: 12 }}>
            {data.lists.map((l) => {
              const tasks = byList.get(l.id) || [];
              return (
                <section key={l.id} aria-label={l.name} style={{ flex: '0 0 280px', maxWidth: '85vw', display: 'flex', flexDirection: 'column', gap: 8, padding: 10, borderRadius: 'var(--radius-2xl)', background: 'var(--surface-subtle)', border: '1px solid var(--border-subtle)' }}>
                  <div style={{ display: 'flex', alignItems: 'center', gap: 8, padding: '2px 4px 4px' }}>
                    <h2 style={{ margin: 0, font: 'var(--type-label)', color: 'var(--text-primary)', flex: 1, minWidth: 0, overflowWrap: 'anywhere' }}>{l.name}</h2>
                    <span style={{ font: 'var(--type-label-sm)', color: 'var(--text-tertiary)' }}>{tasks.length}</span>
                  </div>
                  {tasks.length ? tasks.map((t) => <Card key={t.id} t={t} today={today} showPeople={data.showPeople} />) : <p style={{ margin: 0, padding: '10px 4px', font: 'var(--type-meta)', color: 'var(--text-tertiary)' }}>No tasks</p>}
                </section>
              );
            })}
          </div>
        ) : (
          <div style={{ display: 'flex', flexDirection: 'column', gap: 18, maxWidth: 860 }}>
            {data.lists.map((l) => {
              const tasks = byList.get(l.id) || [];
              return (
                <section key={l.id} aria-label={l.name}>
                  <div style={{ display: 'flex', alignItems: 'center', gap: 10, marginBottom: 8 }}>
                    <h2 style={{ margin: 0, font: 'var(--type-label)', color: 'var(--text-secondary)' }}>{l.name}</h2>
                    <span style={{ font: 'var(--type-label-sm)', color: 'var(--text-tertiary)' }}>{tasks.length}</span>
                  </div>
                  <div style={{ borderRadius: 'var(--radius-2xl)', background: 'var(--surface-default)', border: '1px solid var(--border-subtle)', overflow: 'hidden' }}>
                    {tasks.length ? tasks.map((t, i) => (
                      <div key={t.id} style={{ display: 'flex', alignItems: 'center', gap: 12, flexWrap: 'wrap', padding: '10px 14px', borderTop: i ? '1px solid var(--border-subtle)' : 'none' }}>
                        <DS.Icon name={t.done ? 'circle-check' : 'circle'} size={15} color="var(--text-tertiary)" />
                        <span style={{ flex: '1 1 220px', minWidth: 0, font: 'var(--type-body-sm)', color: t.done ? 'var(--text-tertiary)' : 'var(--text-primary)', overflowWrap: 'anywhere' }}>{t.title}</span>
                        <Labels t={t} />
                        <Meta t={t} today={today} showPeople={data.showPeople} />
                      </div>
                    )) : <p style={{ margin: 0, padding: '10px 14px', font: 'var(--type-meta)', color: 'var(--text-tertiary)' }}>No tasks</p>}
                  </div>
                </section>
              );
            })}
          </div>
        )}
      </div>

      <footer style={{ display: 'flex', justifyContent: 'center', padding: '12px 16px 28px' }}>
        <Footer />
      </footer>
    </main>
  );
}
