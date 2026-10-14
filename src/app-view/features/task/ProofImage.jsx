/*
 * Visual feedback pins on image attachments (file preview). Click "Add pin", click the image, write
 * the comment: it's posted to the task with the pin's position, numbered on the image and tagged in
 * the comment thread. Pins are positioned in image coordinates (0–1), so they stay anchored when
 * the preview zooms. Resolved pins are hidden unless "Show resolved" is on.
 */
import { useState } from 'react';
import { DS } from '@/ds';

function pinsOf(t, attId) {
  return (t.comments || []).filter((c) => c.pin && c.pin.attachmentId === attId).sort((a, b) => a.pin.n - b.pin.n);
}

export function ProofImage({ v }) {
  const app = v && v.ctrl;
  const ui = (app && app.state.ui) || {};
  const [mode, setMode] = useState(false);
  const [draft, setDraft] = useState(null); // { x, y, text }
  const [active, setActive] = useState(null);
  const [showResolved, setShowResolved] = useState(false);
  if (!app || !v.preview || !v.preview.isImage) return v && v.preview ? v.preview.imageNode : null;
  const t = ui.previewTask && app.S.tasks[ui.previewTask];
  const a = t && (t.attachments || []).find((x) => x.id === ui.previewId);
  if (!t || !a) return v.preview.imageNode;
  const zoom = v.preview.zoom || 1;
  const pins = pinsOf(t, a.id);
  const visible = pins.filter((c) => showResolved || !c.pin.resolved);
  const author = (id) => (app.S.users[id] ? app.S.users[id].name : 'Someone');

  const place = (e) => {
    if (!mode) return;
    const r = e.currentTarget.getBoundingClientRect();
    setDraft({ x: (e.clientX - r.left) / r.width, y: (e.clientY - r.top) / r.height, text: '' });
    setMode(false);
  };
  const post = () => {
    const body = (draft.text || '').trim();
    if (!body) return;
    const n = pins.reduce((m, c) => Math.max(m, c.pin.n), 0) + 1;
    app.addPinComment(t.id, { attachmentId: a.id, x: draft.x, y: draft.y, n, resolved: false }, body);
    setDraft(null);
  };
  const resolve = (c, resolved) => { app.setPinResolved(t.id, c.id, resolved); setActive(null); };

  const marker = (c) => (
    <button key={c.id} type="button" onClick={(e) => { e.stopPropagation(); setActive(active === c.id ? null : c.id); }} aria-label={'Pin ' + c.pin.n + ': ' + c.body}
      style={{ position: 'absolute', left: c.pin.x * 100 + '%', top: c.pin.y * 100 + '%', transform: 'translate(-50%, -50%) scale(' + 1 / zoom + ')', width: 26, height: 26, borderRadius: '50% 50% 50% 4px', border: '2px solid var(--surface-default)', background: c.pin.resolved ? 'var(--surface-muted)' : 'var(--accent-primary)', color: c.pin.resolved ? 'var(--text-secondary)' : 'var(--tk-on-accent)', font: '600 12px/1 var(--font-core)', boxShadow: 'var(--shadow-sm)', cursor: 'pointer', zIndex: 2 }}>
      {c.pin.n}
    </button>
  );
  const activeC = visible.find((c) => c.id === active);

  return (
    <div style={{ display: 'flex', flexDirection: 'column', alignItems: 'center', gap: 10, width: '100%' }}>
      <div style={{ display: 'flex', gap: 8, alignItems: 'center', flexWrap: 'wrap', justifyContent: 'center' }}>
        <DS.Button variant={mode ? 'primary' : 'secondary'} size="sm" iconLeft="map-pin" onClick={() => { setMode(!mode); setDraft(null); }}>{mode ? 'Click the image…' : 'Add pin'}</DS.Button>
        {pins.some((c) => c.pin.resolved) ? <DS.Checkbox size="sm" checked={showResolved} label={'Show resolved (' + pins.filter((c) => c.pin.resolved).length + ')'} onChange={() => setShowResolved(!showResolved)} /> : null}
        <span style={{ font: 'var(--type-meta)', color: 'var(--text-inverse-secondary)' }}>{pins.filter((c) => !c.pin.resolved).length} open {pins.filter((c) => !c.pin.resolved).length === 1 ? 'pin' : 'pins'}</span>
      </div>
      <div style={{ maxWidth: '100%', maxHeight: '62vh', overflow: 'auto', display: 'flex', justifyContent: 'center' }}>
        <div onClick={place} style={{ position: 'relative', display: 'inline-block', transform: 'scale(' + zoom + ')', transformOrigin: 'center top', transition: 'var(--transition-surface)', cursor: mode ? 'crosshair' : 'default', lineHeight: 0 }}>
          <img src={v.preview.src} alt={a.name} draggable={false} style={{ display: 'block', maxWidth: '100%', maxHeight: '62vh', objectFit: 'contain', borderRadius: 'var(--radius-lg)' }} />
          {visible.map(marker)}
          {draft ? <span aria-hidden="true" style={{ position: 'absolute', left: draft.x * 100 + '%', top: draft.y * 100 + '%', transform: 'translate(-50%, -50%)', width: 14, height: 14, borderRadius: '50%', background: 'var(--accent-primary)', boxShadow: '0 0 0 4px var(--surface-accent-subtle)' }} /> : null}
        </div>
      </div>
      {draft ? (
        <div style={{ width: 'min(440px, 100%)', padding: 12, borderRadius: 'var(--radius-lg)', background: 'var(--surface-default)', boxShadow: 'var(--shadow-popover)', lineHeight: 'normal' }}>
          <DS.Textarea label="Feedback on this spot" rows={2} value={draft.text} placeholder="The button is 2px too low here" onChange={(e) => setDraft({ ...draft, text: e.target.value })} />
          <div style={{ display: 'flex', gap: 8, justifyContent: 'flex-end', marginTop: 8 }}>
            <DS.Button variant="subtle" size="sm" onClick={() => setDraft(null)}>Cancel</DS.Button>
            <DS.Button variant="primary" size="sm" disabled={!draft.text.trim()} onClick={post}>Post pin</DS.Button>
          </div>
        </div>
      ) : null}
      {activeC ? (
        <div role="dialog" aria-label={'Pin ' + activeC.pin.n} style={{ width: 'min(440px, 100%)', padding: 12, borderRadius: 'var(--radius-lg)', background: 'var(--surface-default)', boxShadow: 'var(--shadow-popover)', lineHeight: 'normal', textAlign: 'left' }}>
          <div style={{ font: 'var(--type-meta)', color: 'var(--text-tertiary)', marginBottom: 4 }}>Pin {activeC.pin.n} · {author(activeC.authorId)}{activeC.pin.resolved ? ' · resolved' : ''}</div>
          <div style={{ font: 'var(--type-body-sm)', color: 'var(--text-primary)', whiteSpace: 'pre-wrap' }}>{activeC.body}</div>
          <div style={{ display: 'flex', gap: 8, justifyContent: 'flex-end', marginTop: 10 }}>
            <DS.Button variant="subtle" size="sm" onClick={() => setActive(null)}>Close</DS.Button>
            <DS.Button variant="secondary" size="sm" iconLeft={activeC.pin.resolved ? 'arrow-left' : 'check'} onClick={() => resolve(activeC, !activeC.pin.resolved)}>{activeC.pin.resolved ? 'Reopen' : 'Resolve'}</DS.Button>
          </div>
        </div>
      ) : null}
    </div>
  );
}

/** "Pin 2 on mockup.png" tag shown above a pinned comment in the thread. */
export function PinTag({ v, commentId }) {
  const app = v && v.ctrl;
  if (!app) return null;
  for (const t of Object.values(app.S.tasks)) {
    const c = (t.comments || []).find((x) => x.id === commentId);
    if (!c) continue;
    if (!c.pin) return null;
    const a = (t.attachments || []).find((x) => x.id === c.pin.attachmentId);
    return (
      <button type="button" onClick={() => app.openPreview(t, a)} disabled={!a} style={{ display: 'inline-flex', alignItems: 'center', gap: 5, margin: '0 0 4px', padding: '2px 8px', borderRadius: 999, border: '1px solid var(--border-subtle)', background: c.pin.resolved ? 'var(--surface-muted)' : 'var(--surface-accent-subtle)', color: 'var(--text-secondary)', font: 'var(--type-label-sm)', cursor: a ? 'pointer' : 'default' }}>
        <DS.Icon name="map-pin" size={12} />Pin {c.pin.n}{a ? ' on ' + a.name : ''}{c.pin.resolved ? ' · resolved' : ''}
      </button>
    );
  }
  return null;
}
