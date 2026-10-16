/*
 * Admin → Support inbox: contact-form messages and mail to support@/hello@ (stored by
 * convex/support.ts), with an internal note, close/reopen and a plain-text reply from support@
 * (convex/admin/ops.ts). Message text is shown as plain text, never as HTML.
 */
import { useEffect, useState } from 'react';
import { useAction, useMutation, useQuery } from 'convex/react';
import { api } from '../../../convex/_generated/api';
import { DS } from '@/ds';
import { Card, Facts, Loading, Page, Pill, SearchBox, Stat, Table, fmtAgo, fmtDateTime, useConfirm, useNav, useRun } from '../ui';

export default function Support({ rest = [] }) {
  return rest[0] ? <MessageDetail id={rest[0]} /> : <Inbox />;
}

function useDebounced(value, ms = 250) {
  const [v, setV] = useState(value);
  useEffect(() => {
    const t = setTimeout(() => setV(value), ms);
    return () => clearTimeout(t);
  }, [value, ms]);
  return v;
}

const SOURCE = { contact: 'Contact form', email: 'Email' };

function StatusPill({ m }) {
  if (m.status === 'closed') return <Pill tone="gray">Closed</Pill>;
  return m.repliedAt ? <Pill tone="blue">Replied</Pill> : <Pill tone="amber">Open</Pill>;
}

/* ───────── list ───────── */

function Inbox() {
  const { go } = useNav();
  const [status, setStatus] = useState('open');
  const [text, setText] = useState('');
  const search = useDebounced(text.trim());
  const data = useQuery(api.admin.ops.supportList, { status, search: search || undefined });

  const columns = [
    {
      key: 'from',
      label: 'From',
      render: (m) => (
        <div style={{ minWidth: 0 }}>
          <div style={{ fontWeight: 500 }}>{m.fromName || m.fromEmail}</div>
          {m.fromName ? <div style={{ font: 'var(--type-meta)', color: 'var(--text-tertiary)' }}>{m.fromEmail}</div> : null}
        </div>
      ),
    },
    {
      key: 'subject',
      label: 'Message',
      render: (m) => (
        <div style={{ minWidth: 0 }}>
          <div style={{ fontWeight: 500 }}>{m.subject}</div>
          <div style={{ font: 'var(--type-meta)', color: 'var(--text-tertiary)' }}>{m.preview}</div>
        </div>
      ),
    },
    { key: 'source', label: 'Via', render: (m) => <span style={{ whiteSpace: 'nowrap' }}>{SOURCE[m.source]}{m.topic ? ` · ${m.topic}` : ''}</span> },
    { key: 'at', label: 'Received', render: (m) => <span title={fmtDateTime(m.at)} style={{ whiteSpace: 'nowrap' }}>{fmtAgo(m.at)}</span> },
    { key: 'status', label: 'Status', render: (m) => <StatusPill m={m} /> },
  ];

  return (
    <Page title="Support inbox" subtitle="Messages from the contact form and mail to support@ and hello@. People only hear back when you reply here or from your own inbox.">
      <div style={{ display: 'grid', gridTemplateColumns: 'repeat(auto-fill, minmax(180px, 1fr))', gap: 12 }}>
        <Stat label="Open" value={data === undefined ? '…' : `${data.openCount}${data.openCountCapped ? '+' : ''}`} hint="Waiting for someone" tone={data?.openCount ? 'danger' : undefined} />
      </div>
      <Card padded={false}>
        <div style={{ display: 'flex', gap: 12, flexWrap: 'wrap', alignItems: 'center', padding: '14px 18px 4px' }}>
          <DS.SegmentedControl
            size="sm"
            value={status}
            onChange={setStatus}
            options={[{ value: 'open', label: 'Open' }, { value: 'closed', label: 'Closed' }, { value: 'all', label: 'All' }]}
          />
          <SearchBox value={text} onChange={setText} placeholder="Search by email or subject" />
        </div>
        <div style={{ padding: '0 6px 8px' }}>
          <Table
            loading={data === undefined}
            columns={columns}
            rows={data?.rows}
            onRow={(m) => go(`/admin/support/${m.id}`)}
            empty={search ? 'No messages match that search.' : status === 'open' ? 'No open messages. All caught up.' : 'No messages yet.'}
          />
        </div>
      </Card>
    </Page>
  );
}

/* ───────── one message ───────── */

function MessageDetail({ id }) {
  const m = useQuery(api.admin.ops.supportGet, { id });
  const setStatus = useMutation(api.admin.ops.supportSetStatus);
  const saveNote = useMutation(api.admin.ops.supportSaveNote);
  const reply = useAction(api.admin.ops.supportReply);
  const run = useRun();
  const [ask, dialog] = useConfirm();
  const [note, setNote] = useState(null);
  const [draft, setDraft] = useState('');
  const [closeAfter, setCloseAfter] = useState(true);
  const [busy, setBusy] = useState('');

  const back = { to: '/admin/support', label: 'Support inbox' };
  if (m === undefined) return <Page title="Message" back={back}><Loading /></Page>;
  if (m === null) return <Page title="Message not found" back={back}><Card><p style={{ margin: 0, font: 'var(--type-body-sm)', color: 'var(--text-secondary)' }}>It may have been removed, or the link is wrong.</p></Card></Page>;

  const noteValue = note ?? m.note;
  const noteDirty = noteValue.trim() !== (m.note || '');

  const toggle = () => run(() => setStatus({ id: m.id, status: m.status === 'open' ? 'closed' : 'open' }), { ok: m.status === 'open' ? 'Closed' : 'Reopened' });
  const onSaveNote = async () => {
    setBusy('note');
    const r = await run(() => saveNote({ id: m.id, note: noteValue }), { ok: 'Note saved' });
    setBusy('');
    if (r !== undefined) setNote(null);
  };
  const onSend = () => ask({
    title: `Send this reply to ${m.fromEmail}?`,
    description: `It goes from support@ as plain text${closeAfter ? ', and the message is closed' : ''}.`,
    confirmLabel: 'Send reply',
    onConfirm: async () => {
      const r = await run(() => reply({ id: m.id, text: draft, close: closeAfter }), { ok: 'Reply sent', fail: 'The reply wasn’t sent' });
      if (r !== undefined) setDraft('');
    },
  });

  return (
    <Page
      title={m.subject}
      subtitle={`${m.fromName ? `${m.fromName} · ` : ''}${m.fromEmail}`}
      back={back}
      actions={(
        <>
          <StatusPill m={m} />
          <DS.Button variant="secondary" size="sm" onClick={toggle}>{m.status === 'open' ? 'Close' : 'Reopen'}</DS.Button>
        </>
      )}
    >
      <div style={{ display: 'grid', gridTemplateColumns: 'repeat(auto-fit, minmax(min(100%, 340px), 1fr))', gap: 16, alignItems: 'start' }}>
        <div style={{ display: 'flex', flexDirection: 'column', gap: 16, minWidth: 0 }}>
          <Card title="Message">
            <div style={{ whiteSpace: 'pre-wrap', overflowWrap: 'anywhere', font: 'var(--type-body-sm)', color: 'var(--text-primary)', lineHeight: 1.55 }}>{m.text}</div>
          </Card>
          <Card title="Reply" description="Sent from support@ as plain text. Their answer comes back to this inbox.">
            <div style={{ display: 'flex', flexDirection: 'column', gap: 12 }}>
              <DS.Textarea value={draft} onChange={(e) => setDraft(e.target.value)} rows={7} maxLength={20000} placeholder={`Hi ${m.fromName ? m.fromName.split(' ')[0] : 'there'},`} />
              <div style={{ display: 'flex', gap: 12, alignItems: 'center', flexWrap: 'wrap', justifyContent: 'space-between' }}>
                <DS.Checkbox checked={closeAfter} onChange={(e) => setCloseAfter(typeof e === 'boolean' ? e : e.target.checked)} label="Close after sending" />
                <DS.Button variant="primary" iconLeft="mail" disabled={draft.trim().length < 2} onClick={onSend}>Send reply</DS.Button>
              </div>
            </div>
          </Card>
        </div>
        <div style={{ display: 'flex', flexDirection: 'column', gap: 16, minWidth: 0 }}>
          <Card title="Details">
            <Facts items={[
              ['From', m.fromName ? `${m.fromName} <${m.fromEmail}>` : m.fromEmail],
              ['Via', `${SOURCE[m.source]}${m.topic ? ` · ${m.topic}` : ''}`],
              ['Received', fmtDateTime(m.at)],
              ['Replied', m.repliedAt ? fmtDateTime(m.repliedAt) : 'Not yet'],
              ['Status', m.status === 'open' ? 'Open' : 'Closed'],
            ]} />
          </Card>
          <Card title="Internal note" description="Only admins see this.">
            <div style={{ display: 'flex', flexDirection: 'column', gap: 10 }}>
              <DS.Textarea value={noteValue} onChange={(e) => setNote(e.target.value)} rows={4} maxLength={5000} placeholder="What's going on, who's handling it…" />
              <div>
                <DS.Button variant="secondary" size="sm" loading={busy === 'note'} disabled={!noteDirty} onClick={onSaveNote}>Save note</DS.Button>
              </div>
            </div>
          </Card>
        </div>
      </div>
      {dialog}
    </Page>
  );
}
