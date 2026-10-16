'use client';

/* The announcement set in Admin → Switches & banner (convex/admin/ops.ts), read through the public
   api.pricing.announcement query. A slim bar at the top of the app; dismissing it hides that
   announcement on this device (remembered by its text, so a new announcement shows again). */
import { useQuery } from 'convex/react';
import { useEffect, useState } from 'react';
import { api } from '../../../convex/_generated/api';
import { DS } from '@/ds';

const KEY = 'taskeni.announcement.dismissed';
const minute = () => Math.floor(Date.now() / 60e3) * 60e3;

function readDismissed() {
  try { return localStorage.getItem(KEY) || ''; } catch { return ''; }
}

/** The bar itself, also used for the admin preview (`preview` drops the live region). `onDismiss` adds the close button. */
export function AnnouncementBar({ text, tone = 'info', link, onDismiss, preview = false, style }) {
  const warn = tone === 'warning';
  return (
    <div {...(preview ? {} : { role: 'status', 'aria-live': 'polite' })} style={{
      display: 'flex', alignItems: 'center', gap: 10, minWidth: 0, maxWidth: '100%',
      padding: onDismiss ? '4px 4px 4px 12px' : '7px 12px', borderRadius: 'var(--radius-lg)',
      background: warn ? 'var(--surface-warning-subtle)' : 'var(--surface-info-subtle)',
      border: '1px solid var(--border-subtle)', color: 'var(--text-primary)',
      boxShadow: 'var(--shadow-popover)', font: 'var(--type-body-sm)', ...style,
    }}>
      <span style={{ display: 'inline-flex', flex: '0 0 auto', color: warn ? 'var(--text-warning)' : 'var(--text-info)' }}>
        <DS.Icon name={warn ? 'triangle-alert' : 'info'} size={16} />
      </span>
      <span style={{ flex: '1 1 auto', minWidth: 0, overflowWrap: 'anywhere' }}>
        {text}
        {link ? (
          <>
            {' '}
            <a href={link} target="_blank" rel="noopener noreferrer" style={{ color: 'var(--text-link)', fontWeight: 500, whiteSpace: 'nowrap' }}>Learn more</a>
          </>
        ) : null}
      </span>
      {onDismiss ? <DS.IconButton icon="x" label="Dismiss announcement" size="sm" onClick={onDismiss} /> : null}
    </div>
  );
}

export default function AnnouncementBanner() {
  const [now, setNow] = useState(minute);
  useEffect(() => {
    const t = setInterval(() => setNow(minute()), 60e3);
    return () => clearInterval(t);
  }, []);
  const a = useQuery(api.pricing.announcement, { now });
  const [dismissed, setDismissed] = useState(readDismissed);

  if (!a || !a.text || dismissed === a.text) return null;
  const dismiss = () => {
    try { localStorage.setItem(KEY, a.text); } catch { /* private mode: hide for this visit only */ }
    setDismissed(a.text);
  };
  return (
    <div style={{
      position: 'fixed', top: 'calc(env(safe-area-inset-top, 0px) + 8px)', left: '50%', transform: 'translateX(-50%)',
      zIndex: 'var(--z-toast)', width: 'max-content', maxWidth: 'min(720px, calc(100vw - 32px))',
    }}>
      <AnnouncementBar text={a.text} tone={a.tone} link={a.link} onDismiss={dismiss} />
    </div>
  );
}
