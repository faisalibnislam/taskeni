/*
 * Timings of the client's two hot paths on a large workspace (3,000 tasks, 12,000 comments,
 * 24,000 history rows): one save (a keystroke, a drag) and taking in one server update.
 * Opt-in, since timings depend on the machine:  PERF=1 npx vitest run src/app-view/sync.perf.test.js
 */
import { describe, it, expect } from 'vitest';
import { buildState, diffState, reconcile, clone, changedDocs, diffChanged, refreshShadow } from './sync';
import { bigWorkspace } from './perfFixture';

const INVERSE = ['tasks', 'lists', 'boards', 'series', 'comments', 'categories', 'stars', 'placements'];

function time(fn, n = 20) {
  fn(); fn();
  const t = performance.now();
  for (let i = 0; i < n; i++) fn();
  return (performance.now() - t) / n;
}

describe.skipIf(!process.env.PERF)('sync hot paths (large workspace)', () => {
  const data = bigWorkspace();
  const parts = { boot: data.boot, core: data.core, tasks: data.tasks, threads: data.threads, notes: data.notes, votes: data.votes, placements: data.placements };
  const rows = [];
  const report = (name, ms) => rows.push(name.padEnd(46) + ms.toFixed(2).padStart(8) + ' ms');

  it('save: full diff both ways + deep copy (before)', () => {
    const S = buildState(parts);
    let shadow = clone(S);
    let n = 0;
    report('save, before (diff + inverse diff + clone)', time(() => {
      S.tasks.t1.title = 'Edited ' + n++;
      const ops = diffState(shadow, S);
      diffState(S, shadow).filter((o) => INVERSE.includes(o.c));
      shadow = clone(S);
      expect(ops.length).toBe(1);
    }));
  });

  it('save: changed documents only (after)', () => {
    const S = buildState(parts);
    const shadow = clone(S);
    let n = 0;
    report('save, after (changedDocs + 2 narrow diffs + refresh)', time(() => {
      S.tasks.t1.title = 'Edited ' + n++;
      const changed = changedDocs(shadow, S);
      const ops = diffChanged(shadow, S, changed);
      diffChanged(S, shadow, changed).filter((o) => INVERSE.includes(o.c));
      refreshShadow(shadow, S, changed);
      expect(ops.length).toBe(1);
    }));
  });

  it('server update: rebuild + merge + deep copy (before)', () => {
    const S = buildState(parts);
    let n = 0;
    report('server update, before (build + reconcile + clone)', time(() => {
      data.tasks[1].title = 'Remote ' + n++;
      reconcile(S, buildState(parts));
      clone(S);
    }));
  });

  it('server update: rebuild + merge + refresh (after)', () => {
    const S = buildState(parts);
    const shadow = clone(S);
    let n = 0;
    report('server update, after (build + reconcile + refresh)', time(() => {
      data.tasks[1].title = 'Remote ' + n++;
      reconcile(S, buildState(parts));
      refreshShadow(shadow, S);
    }));
    report('  of which buildState', time(() => buildState(parts)));
    const fresh = buildState(parts);
    report('  of which reconcile (no change)', time(() => reconcile(S, fresh)));
    report('  of which changedDocs (no change)', time(() => changedDocs(shadow, S)));
    process.stdout.write('\n' + rows.join('\n') + '\n');
  });
});
