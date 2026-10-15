/*
 * Smart search for ⌘K and the search page: tasks and comments that match by meaning, shown as a
 * "Smart results" group under the keyword results. Only runs while the workspace's AI helpers are
 * on (the server checks again); while they're off nothing is sent and search stays keyword-only.
 */
import { useEffect, useState } from 'react';
import { useAction, useQuery } from 'convex/react';
import { api } from '../../../convex/_generated/api';

const MIN_CHARS = 3;
const DEBOUNCE_MS = 450;

/** `{ on, hits, loading }` for a query string. Hits exclude what keyword search already finds. */
export function useSmartSearch(wsId, q) {
  const on = useQuery(api.smartSearch.enabled, wsId ? { wsId } : 'skip') === true;
  const search = useAction(api.smartSearch.search);
  const [res, setRes] = useState({ key: '', hits: [] });
  const text = (q || '').trim();
  const key = wsId + '\n' + text;
  useEffect(() => {
    if (!on || text.length < MIN_CHARS) return undefined;
    let live = true;
    const t = setTimeout(() => {
      search({ wsId, q: text })
        .then((hits) => { if (live) setRes({ key, hits: hits || [] }); })
        .catch(() => { if (live) setRes({ key, hits: [] }); });
    }, DEBOUNCE_MS);
    return () => { live = false; clearTimeout(t); };
  }, [on, text, wsId, key, search]);
  const active = on && text.length >= MIN_CHARS;
  return { on, hits: active && res.key === key ? res.hits : [], loading: active && res.key !== key };
}
