/*
 * Board → Request form (a public intake page) and Board → Email to this board (a private
 * address that turns forwarded emails into tasks).
 */
import { useState } from 'react';
import { useMutation, useQuery } from 'convex/react';
import { api } from '../../../../convex/_generated/api';
import { DS } from '@/ds';
import { errorText, Note, SecretBox } from '../ui';

export function FormDialog({ app, boardId, onClose }) {
  const S = app.S;
  const board = S.boards[boardId];
  const form = useQuery(api.forms.forBoard, board ? { boardId } : 'skip');
  const save = useMutation(api.forms.save);
  const rotate = useMutation(api.forms.rotate);
  const [draft, setDraft] = useState(null);
  if (!board) return null;
  const lists = board.listOrder.map((id) => S.lists[id]).filter((l) => l && !l.archived);
  const fields = (board.fields || []).filter((f) => f.name !== 'Requester email');
  const cur = draft || (form ? { ...form } : form === null ? { enabled: true, title: 'Request for ' + board.name, intro: '', listId: lists[0] ? lists[0].id : '', fieldIds: [] } : null);
  const url = form ? location.origin + '/f/' + form.token : null;
  const submit = async () => {
    try {
      await save({ boardId, enabled: cur.enabled, title: cur.title, intro: cur.intro, listId: cur.listId, fieldIds: cur.fieldIds });
      setDraft(null);
      app.pushToast({ tone: 'success', title: cur.enabled ? 'Form saved' : 'Form turned off' });
    } catch (err) { app.pushToast({ tone: 'error', title: "Couldn't save the form", description: errorText(err) }); }
  };
  return (
    <DS.Dialog open title={'Request form · ' + board.name} description="Anyone with the link can send a request — no account needed. Each request becomes a task, with the requester’s email in a “Requester email” field. They get a receipt and an email when it’s done." width={560} onClose={onClose}>
      {!cur ? <DS.Spinner size={18} /> : (
        <div style={{ display: 'flex', flexDirection: 'column', gap: 14 }}>
          <DS.Switch checked={cur.enabled} label="Accept requests" description="Turning it off closes the link immediately." onChange={() => setDraft({ ...cur, enabled: !cur.enabled })} />
          <DS.Input label="Form title" value={cur.title} onChange={(e) => setDraft({ ...cur, title: e.target.value })} />
          <DS.Textarea label="Intro" rows={3} value={cur.intro} placeholder="Tell us what you need and when. We reply within two working days." onChange={(e) => setDraft({ ...cur, intro: e.target.value })} />
          <DS.Select label="New requests go to" value={cur.listId} options={lists.map((l) => ({ value: l.id, label: l.name }))} onChange={(v) => setDraft({ ...cur, listId: v })} />
          {fields.length ? (
            <div>
              <div style={{ font: 'var(--type-label)', color: 'var(--text-secondary)', marginBottom: 6 }}>Also ask for</div>
              <div style={{ display: 'flex', flexDirection: 'column', gap: 6 }}>
                {fields.map((f) => <DS.Checkbox key={f.id} size="sm" label={f.name} checked={cur.fieldIds.includes(f.id)} onChange={() => setDraft({ ...cur, fieldIds: cur.fieldIds.includes(f.id) ? cur.fieldIds.filter((x) => x !== f.id) : cur.fieldIds.concat([f.id]) })} />)}
              </div>
            </div>
          ) : <Note>Custom fields on this board can be added to the form. Add them from the board menu → Custom fields.</Note>}
          {url ? <SecretBox label="Public link" value={url} onCopied={() => app.pushToast({ title: 'Link copied' })} /> : null}
          <div style={{ display: 'flex', gap: 8, justifyContent: 'flex-end', flexWrap: 'wrap' }}>
            {url ? <DS.Button variant="subtle" onClick={async () => { try { await rotate({ boardId }); app.pushToast({ title: 'New link created', description: 'The old link stopped working.' }); } catch (err) { app.pushToast({ tone: 'error', title: "Couldn't change the link", description: errorText(err) }); } }}>New link</DS.Button> : null}
            {url ? <DS.Button variant="secondary" iconLeft="arrow-up-right" onClick={() => window.open(url, '_blank', 'noopener')}>Preview</DS.Button> : null}
            <DS.Button variant="primary" onClick={submit}>{form ? 'Save' : 'Create form'}</DS.Button>
          </div>
        </div>
      )}
    </DS.Dialog>
  );
}

export function InboxDialog({ app, boardId, onClose }) {
  const board = app.S.boards[boardId];
  const info = useQuery(api.inbound.address, board ? { boardId } : 'skip');
  const setAddress = useMutation(api.inbound.setAddress);
  if (!board) return null;
  const toggle = async (enabled) => {
    try { await setAddress({ boardId, enabled }); app.pushToast({ tone: 'success', title: enabled ? 'Address ready' : 'Address turned off' }); }
    catch (err) { app.pushToast({ tone: 'error', title: 'Something went wrong', description: errorText(err) }); }
  };
  return (
    <DS.Dialog open title={'Email to ' + board.name} description="Forward or send an email to this address and it becomes a task in the first list: the subject is the title, the message the description, and attachments become files. You get a reply with the link." width={520} onClose={onClose}>
      {info === undefined ? <DS.Spinner size={18} /> : !info.available ? (
        <Note>Email to task isn’t set up on this server yet (it needs the inbound email domain).</Note>
      ) : (
        <div style={{ display: 'flex', flexDirection: 'column', gap: 14 }}>
          {info.address ? <SecretBox label="This board’s address" value={info.address} onCopied={() => app.pushToast({ title: 'Address copied' })} /> : <Note>This board has no address yet.</Note>}
          <Note>Only emails from people in this workspace who can see the board are accepted, and the sender’s domain has to pass email authentication — so forged senders can’t add tasks. Keep the address private.</Note>
          <div style={{ display: 'flex', gap: 8, justifyContent: 'flex-end' }}>
            {info.address ? <DS.Button variant="subtle" onClick={() => toggle(false)}>Turn off</DS.Button> : null}
            <DS.Button variant="primary" onClick={() => toggle(true)}>{info.address ? 'New address' : 'Create address'}</DS.Button>
          </div>
        </div>
      )}
    </DS.Dialog>
  );
}
