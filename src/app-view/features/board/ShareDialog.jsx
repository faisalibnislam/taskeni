/*
 * Board → Share with clients (Pro and Business): read-only links to the board for people outside
 * the workspace. Only the token's hash is stored on the server, so the full link is shown when
 * it's created; this browser remembers the links it created so they can be copied again.
 */
import { useState } from 'react';
import { useMutation, useQuery } from 'convex/react';
import { api } from '../../../../convex/_generated/api';
import { DS } from '@/ds';
import { errorText, Note, Row, SecretBox } from '../ui';

const STORE_KEY = 'tk-share-links';
const EXPIRY = [
  { value: '7', label: '7 days' },
  { value: '30', label: '30 days' },
  { value: '90', label: '90 days' },
  { value: 'never', label: 'Never' },
];

function remembered() {
  try { return JSON.parse(localStorage.getItem(STORE_KEY) || '{}') || {}; } catch { return {}; }
}
function remember(id, token) {
  try { localStorage.setItem(STORE_KEY, JSON.stringify({ ...remembered(), [id]: token })); } catch { /* private mode: copy right away instead */ }
}

export const shareUrl = (token) => (typeof location !== 'undefined' ? location.origin : 'https://app.taskeni.app') + '/s/' + token;

export function ShareDialog({ app, boardId, onClose }) {
  const board = app.S.boards[boardId];
  const info = useQuery(api.share.list, board ? { boardId } : 'skip');
  const create = useMutation(api.share.create);
  const revoke = useMutation(api.share.revoke);
  const [expiry, setExpiry] = useState('30');
  const [showPeople, setShowPeople] = useState(false);
  const [showGuide, setShowGuide] = useState(false);
  const [fresh, setFresh] = useState(null);
  const [busy, setBusy] = useState(false);
  const [tokens, setTokens] = useState(remembered);
  if (!board) return null;
  const day = (ms) => app.T.fmtLong(app.T.toISO(new Date(ms)));

  const make = async () => {
    setBusy(true);
    try {
      const r = await create({ boardId, expiresInDays: expiry === 'never' ? null : Number(expiry), showPeople, showGuide });
      remember(r.id, r.token);
      setTokens(remembered());
      setFresh(shareUrl(r.token));
      app.pushToast({ tone: 'success', title: 'Link created' });
    } catch (err) {
      app.pushToast({ tone: 'error', title: "Couldn't create the link", description: errorText(err) });
    } finally {
      setBusy(false);
    }
  };
  const stop = async (id) => {
    try {
      await revoke({ id });
      app.pushToast({ title: 'Link revoked' });
    } catch (err) {
      app.pushToast({ tone: 'error', title: "Couldn't revoke the link", description: errorText(err) });
    }
  };
  const copy = (token) => { navigator.clipboard?.writeText(shareUrl(token)); app.pushToast({ title: 'Link copied' }); };

  return (
    <DS.Dialog open title={'Share with clients · ' + board.name} description="Read-only, no sign-in. Never shows comments, files or descriptions." width={580} onClose={onClose}>
      {info === undefined ? <DS.Spinner size={18} /> : !info.allowed ? (
        <Note>Client share links are part of the Pro and Business plans. This workspace is on {info.planName}. Guests are another way to let a client follow along: invite them from Board members.</Note>
      ) : (
        <div style={{ display: 'flex', flexDirection: 'column', gap: 16 }}>
          {info.privateBoard ? (
            <Note tone="warning">This board is private, so it can’t be shared with a link, and existing links don’t work while it stays private. Make it visible to the workspace to share it.</Note>
          ) : (
            <div style={{ display: 'flex', flexDirection: 'column', gap: 12 }}>
              <div>
                <div style={{ font: 'var(--type-label)', color: 'var(--text-secondary)', marginBottom: 8 }}>Link expires after</div>
                <DS.SegmentedControl options={EXPIRY} value={expiry} onChange={setExpiry} />
              </div>
              <DS.Checkbox size="sm" label="Show assignee names" description="First names only." checked={showPeople} onChange={() => setShowPeople(!showPeople)} />
              <DS.Checkbox size="sm" label="Show the board guide" description={info.hasGuide ? 'Visitors can read it, with the list and label legend.' : 'This board has no guide yet. Write one in the Guide view.'} checked={showGuide} onChange={() => setShowGuide(!showGuide)} />
              <div><DS.Button variant="primary" iconLeft="link" disabled={busy} onClick={make}>Create link</DS.Button></div>
              {fresh ? <SecretBox label="New link" value={fresh} onCopied={() => app.pushToast({ title: 'Link copied' })} /> : null}
            </div>
          )}
          <div>
            <div style={{ font: 'var(--type-label)', color: 'var(--text-secondary)' }}>Active links</div>
            {!info.links.length ? (
              <p style={{ margin: '8px 0 0', font: 'var(--type-body-sm)', color: 'var(--text-tertiary)' }}>No active links. Links you create show here with their view count.</p>
            ) : info.links.map((l, i) => (
              <Row
                key={l.id}
                first={i === 0}
                title={'…/s/' + l.prefix + '…'}
                meta={['Created ' + day(l.createdAt), l.expiresAt ? 'expires ' + day(l.expiresAt) : 'never expires', l.views === 1 ? '1 view' : l.views + ' views', l.showPeople ? 'shows names' : null, l.showGuide ? 'shows the guide' : null].filter(Boolean).join(' · ')}
              >
                {tokens[l.id] ? <DS.Button size="sm" variant="secondary" iconLeft="copy" onClick={() => copy(tokens[l.id])}>Copy</DS.Button> : null}
                <DS.Button size="sm" variant="subtle" onClick={() => stop(l.id)}>Revoke</DS.Button>
              </Row>
            ))}
            {info.links.some((l) => !tokens[l.id]) ? <p style={{ margin: '8px 0 0', font: 'var(--type-meta)', color: 'var(--text-tertiary)' }}>Links created in another browser can’t be copied here: only a fingerprint of each link is stored. Create a new one if you need it again.</p> : null}
          </div>
        </div>
      )}
    </DS.Dialog>
  );
}
