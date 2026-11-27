'use client';

/*
 * The Keni AI console and the sample work it reads, drawn in the app's language for the Keni AI
 * page (KeniAiSections.jsx). Driven by useKeniPlayer (./player.js); scripts in ./data.js.
 * The Apply, Undo and tick boxes are real controls: the visitor can untick a change, apply the
 * rest and take the batch back. Styles: ./keni-page.css (.kp-*).
 */
import { Icon } from '@/site/ui';
import { AV, PHOTO, TINT } from '../bits';
import { PEOPLE, TASKS } from './data';
import { stageTasks } from './player';

export const Mark = ({ size = 22, className = 'kp-mark' }) => (
  // eslint-disable-next-line @next/next/no-img-element
  <img src="/brand/keni-ai-mark.svg" alt="" width={size} height={size} className={className} />
);
export const Av = ({ who }) => (
  <span className="kp-av" style={{ background: AV[who] }} title={PEOPLE[who]}>
    {who}
    {/* eslint-disable-next-line @next/next/no-img-element */}
    {PHOTO[who] ? <img src={PHOTO[who]} alt="" width={24} height={24} loading="lazy" /> : null}
  </span>
);
export const Chip = ({ tint = 'sage', children }) => <span className="kp-chip" style={{ background: TINT[tint][0], color: TINT[tint][1] }}>{children}</span>;
export const UndoIcon = () => (
  <svg width="15" height="15" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="1.7" strokeLinecap="round" strokeLinejoin="round" aria-hidden="true"><path d="M9 14 4 9l5-5" /><path d="M4 9h10.5a5.5 5.5 0 0 1 0 11H11" /></svg>
);

/** Text that arrives a piece at a time; the rest holds its space so nothing jumps. */
function Stream({ text, count, by = 'word', caret }) {
  const parts = by === 'word' ? text.split(' ') : null;
  const head = by === 'word' ? parts.slice(0, count).join(' ') : text.slice(0, count);
  const rest = by === 'word' ? (count < parts.length ? (count ? ' ' : '') + parts.slice(count).join(' ') : '') : text.slice(count);
  return (
    <>
      {head}
      {caret ? <span className="kp-caret" aria-hidden="true" /> : null}
      {rest ? <span className="kp-ghost" aria-hidden="true">{rest}</span> : null}
    </>
  );
}

function Reading({ cap, b }) {
  return (
    <div className="kp-reading" data-on={b.readOn || undefined} aria-hidden={!b.readOn || undefined}>
      <span className="kp-reading-label">
        {b.reading ? <><span className="kp-spin" aria-hidden="true" />{cap.reading}</> : <><Icon name="eye" size={14} />Read</>}
      </span>
      <span className="kp-sources">
        {cap.sources.map((src, i) => (
          <span key={src} className="kp-src" data-lit={i < b.lit || undefined} data-now={b.reading && i === b.lit - 1 ? '' : undefined}>{src}</span>
        ))}
      </span>
    </div>
  );
}

function Actions({ cap, b, applied, picked, dispatch }) {
  const n = picked.length;
  if (!b.done) return null;
  if (applied) {
    return (
      <div className="kp-actions" data-applied="">
        <span className="kp-ok"><Icon name="circle-check" size={16} />{cap.done(n)}</span>
        {cap.undo
          ? <button type="button" className="kp-mbtn kp-mbtn-line" onClick={() => dispatch({ type: 'undo' })}><UndoIcon />Undo</button>
          : <button type="button" className="kp-mbtn kp-mbtn-line" onClick={() => dispatch({ type: 'replay' })}><Icon name="repeat" size={14} />Replay</button>}
      </div>
    );
  }
  return (
    <div className="kp-actions">
      <button type="button" className="kp-mbtn kp-mbtn-ink" disabled={!n} onClick={() => dispatch({ type: 'apply' })}>
        <Icon name="check" size={15} />{cap.apply(n)}
      </button>
      {cap.alt ? <span className="kp-mbtn kp-mbtn-quiet" aria-hidden="true">{cap.alt}</span> : null}
    </div>
  );
}

function Checks({ cap, b, applied, off, dispatch, render }) {
  return (
    <ul className="kp-checks" aria-label={cap.itemsTitle}>
      {cap.items.map((it, i) => {
        const shown = i < b.shown;
        const on = !off.includes(i);
        return (
          <li key={it.text} className="kp-check" data-show={shown || undefined} data-on={on || undefined} data-done={applied && on ? '' : undefined} inert={!shown || undefined}>
            <label>
              <input type="checkbox" checked={on} disabled={!!applied} onChange={() => dispatch({ type: 'toggle', i })} />
              <span className="kp-box" aria-hidden="true"><Icon name="check" size={12} strokeWidth={2.2} /></span>
              {render ? render(it) : <span className="kp-check-text">{it.text}</span>}
            </label>
          </li>
        );
      })}
    </ul>
  );
}

function Press({ cap, b, label, alt }) {
  return (
    <div className="kp-press-row" aria-hidden="true">
      {alt ? <span className="kp-mbtn kp-mbtn-line"><Mark size={14} className="kp-mark-sm" />{alt}</span> : null}
      <span className="kp-mbtn kp-mbtn-line" data-pressed={b.pressed || undefined}>
        <Mark size={14} className="kp-mark-sm" />{b.reading ? cap.busy : label}
      </span>
    </div>
  );
}

function Cites({ keys, onCite }) {
  return (
    <span className="kp-cites">
      {keys.map((k) => <span key={k} className="kp-cite" onPointerEnter={() => onCite(k)} onPointerLeave={() => onCite(null)}>{k}</span>)}
    </span>
  );
}

function Body({ cap, tl, b, applied, off, picked, dispatch, onCite }) {
  const common = { cap, b, applied, off, dispatch };

  if (cap.kind === 'ask') {
    const keys = TASKS.filter((x) => cap.cites.includes(x.id)).map((x) => x.key);
    return (
      <>
        <div className="kp-q">
          <span className="kp-q-text"><Stream text={cap.input} count={b.typed} by="char" caret={b.typing} /></span>
          <Av who="DF" />
        </div>
        <Reading cap={cap} b={b} />
        <div className="kp-a" data-on={b.words > 0 || undefined}>
          <Mark size={24} className="kp-a-mark" />
          <div className="kp-a-main">
            <p className="kp-a-text"><Stream text={cap.answer} count={b.words} /></p>
            {!cap.items ? <div className="kp-fade" data-on={b.done || undefined}><Cites keys={keys} onCite={onCite} /></div> : null}
            {cap.items ? (
              <div className="kp-fade" data-on={b.shown > 0 || undefined}>
                <p className="kp-sub">{cap.itemsTitle}</p>
                <Checks {...common} />
                <Actions cap={cap} b={b} applied={applied} picked={picked} dispatch={dispatch} />
              </div>
            ) : null}
          </div>
        </div>
      </>
    );
  }

  if (cap.kind === 'points') {
    return (
      <>
        <div className="kp-box-card">
          <div className="kp-box-head"><b>At a glance</b><Press cap={cap} b={b} label={cap.press} /></div>
          <div className="kp-glance">
            <span><b>12</b><small>Open</small></span><span><b>2</b><small>Overdue</small></span><span><b>3</b><small>Due this week</small></span>
          </div>
        </div>
        <Reading cap={cap} b={b} />
        <div className="kp-fade" data-on={b.shown > 0 || undefined}>
          <p className="kp-sub"><Mark size={14} className="kp-mark-sm" />{cap.title}</p>
          <ul className="kp-points">
            {cap.items.map((it, i) => (
              <li key={it.text} data-show={i < b.shown || undefined}><span>{it.text}</span> <Cites keys={it.keys} onCite={onCite} /></li>
            ))}
          </ul>
        </div>
      </>
    );
  }

  if (cap.kind === 'steps') {
    return (
      <>
        <div className="kp-task-head">
          <span className="kp-key">TSK-274</span>
          <b>Launch email for the calendar view</b>
          <span className="kp-task-meta"><Chip tint="melon">Email</Chip><span>Content calendar · Scheduled</span><Av who="MR" /></span>
        </div>
        <Press cap={cap} b={b} label={cap.press} alt={cap.pressAlt} />
        <Reading cap={cap} b={b} />
        <div className="kp-soft kp-fade" data-on={b.shown > 0 || undefined}>
          <p className="kp-sub">{cap.itemsTitle}</p>
          <Checks {...common} />
          <Actions cap={cap} b={b} applied={applied} picked={picked} dispatch={dispatch} />
        </div>
      </>
    );
  }

  if (cap.kind === 'notes') {
    return (
      <>
        <div className="kp-field">
          <span className="kp-field-label">Meeting notes</span>
          <div className="kp-textarea"><Stream text={cap.input} count={b.typed} by="char" caret={b.typing} /></div>
        </div>
        <Press cap={cap} b={b} label={cap.press} />
        <Reading cap={cap} b={b} />
        <div className="kp-fade" data-on={b.shown > 0 || undefined}>
          <p className="kp-sub">{cap.itemsTitle}</p>
          <Checks {...common} render={(it) => (
            <span className="kp-draft">
              <span className="kp-check-text">{it.text}</span>
              <span className="kp-draft-meta"><Av who={it.who} /><Chip tint="sage">{it.due}</Chip>{it.label ? <Chip tint={it.label[1]}>{it.label[0]}</Chip> : null}</span>
            </span>
          )} />
          <Actions cap={cap} b={b} applied={applied} picked={picked} dispatch={dispatch} />
        </div>
      </>
    );
  }

  if (cap.kind === 'prose') {
    return (
      <>
        <div className="kp-box-card">
          <div className="kp-box-head"><b>This week</b><Press cap={cap} b={b} label={cap.press} /></div>
          <div className="kp-glance">
            {cap.stats.map(([n, l]) => <span key={l}><b>{n}</b><small>{l}</small></span>)}
          </div>
        </div>
        <Reading cap={cap} b={b} />
        <div className="kp-a" data-on={b.words > 0 || undefined}>
          <Mark size={24} className="kp-a-mark" />
          <div className="kp-a-main">
            <p className="kp-sub">Summary</p>
            <p className="kp-a-text"><Stream text={cap.answer} count={b.words} /></p>
          </div>
        </div>
      </>
    );
  }

  // search
  return (
    <>
      <div className="kp-search">
        <Icon name="search" size={17} />
        <span className="kp-search-text"><Stream text={cap.input} count={b.typed} by="char" caret={b.typing || (!b.readOn && tl.typeLen > 0)} /></span>
        <span className="kp-kbd" aria-hidden="true">esc</span>
      </div>
      <Reading cap={cap} b={b} />
      <div className="kp-fade" data-on={b.shown > 0 || undefined}>
        <p className="kp-group">Tasks</p>
        <p className="kp-none">No tasks with those words</p>
        <p className="kp-group"><Mark size={14} className="kp-mark-sm" />Keni AI search</p>
        <ul className="kp-results">
          {cap.items.map((it, i) => (
            <li key={it.text} data-show={i < b.shown || undefined}>
              <Mark size={16} className="kp-mark-sm" />
              <span><b>{it.text}</b><small>{it.meta}</small></span>
            </li>
          ))}
        </ul>
      </div>
    </>
  );
}

/** The console: title bar, the script's body, and the footnote. `docked` draws the chat box under it, like the app's dock. */
export function KeniConsole({ player, onCite = () => {}, docked = false, id, labelledBy }) {
  const { cap, tl, b, applied, s, picked, dispatch, auto, reduce } = player;
  const chat = docked && cap.kind === 'ask';
  return (
    <div className="kp-console" data-docked={docked || undefined} id={id} role={labelledBy ? 'tabpanel' : undefined} aria-labelledby={labelledBy}>
      <div className="kp-console-bar">
        <span className="kp-console-title"><Mark size={20} /><b>{cap.place}</b><small>{cap.sub}</small></span>
        {!auto && b.done && !reduce
          ? <button type="button" className="kp-icon-btn" onClick={() => dispatch({ type: 'replay' })} aria-label="Play this again"><Icon name="repeat" size={15} /></button>
          : <span className="kp-kbd" aria-hidden="true">esc</span>}
      </div>
      <div className="kp-console-body" key={cap.id}>
        <Body cap={cap} tl={tl} b={b} applied={applied} off={s.off} picked={picked} dispatch={dispatch} onCite={onCite} />
      </div>
      {chat ? (
        <div className="kp-compose" aria-hidden="true">
          <div className="kp-input"><span>Ask about your boards, or type / for actions</span><span className="kp-send"><Icon name="arrow-up" size={15} strokeWidth={2.2} /></span></div>
        </div>
      ) : null}
      <p className="kp-foot kp-fade" data-on={b.done || undefined}>{cap.foot || 'Nothing changes until you click Apply.'}</p>
      <p className="kp-sr" aria-live="polite">{player.live}</p>
    </div>
  );
}

/** The sample work Keni AI reads: tasks light up while read, get marked when cited, change on Apply. */
export function KeniStage({ player, hover }) {
  const { cap, b, applied, picked } = player;
  const { list, changed } = stageTasks(cap, applied, picked);
  const boards = ['Content calendar', 'Product launch'];
  const nRead = cap.reads.length;
  const readNow = b.reading ? Math.ceil(b.readFrac * nRead) : b.readDone ? nRead : 0;
  const litIds = new Set(cap.reads.slice(0, readNow));
  const cited = b.answered && (cap.answer ? true : b.shown > 0);
  let status = 'Sample workspace';
  if (b.reading) status = nRead ? 'Reading ' + nRead + (nRead === 1 ? ' task' : ' tasks') : 'Reading your notes';
  else if (applied && (changed.size || cap.kind === 'notes')) status = 'Applied as one batch';
  else if (b.readDone && cap.cites.length) status = cap.kind === 'search' ? 'Found by meaning' : 'Cited in the answer';
  return (
    <div className="kp-stage" role="group" aria-label="Sample tasks Keni AI reads">
      <div className="kp-stage-head">
        <span className="kp-ws"><span className="kp-ws-tile">T</span><b>Taskeni Team</b></span>
        <span className="kp-stage-status" data-live={b.reading || undefined}>{status}</span>
      </div>
      {boards.map((board) => (
        <div key={board} className="kp-board">
          <p className="kp-board-name">{board}</p>
          <ul className="kp-cards">
            {list.filter((x) => x.board === board).map((x) => {
              const isCited = (cited && cap.cites.includes(x.id)) || hover === x.key;
              return (
                <li key={x.id} className="kp-task" data-lit={litIds.has(x.id) || undefined} data-cited={isCited || undefined} data-changed={changed.has(x.id) || undefined} data-fresh={x.fresh || undefined}>
                  <span className="kp-task-main">
                    <span className="kp-task-title">{x.title}</span>
                    <span className="kp-task-sub">{x.key} · {x.list}{x.fresh ? <span className="kp-new">New</span> : null}</span>
                  </span>
                  <span className="kp-task-side">
                    {x.check ? <span key={'c' + x.check} className="kp-pop kp-chip kp-chip-soft"><Icon name="circle-check" size={12} />{x.check}</span> : null}
                    <span key={'d' + x.due} className="kp-pop"><Chip tint={x.tone}>{x.due}</Chip></span>
                    <span key={'w' + x.who.join()} className="kp-pop kp-avs">{x.who.map((w) => <Av key={w} who={w} />)}</span>
                  </span>
                </li>
              );
            })}
          </ul>
        </div>
      ))}
      <p className="kp-legend"><span><i data-k="lit" />Read</span><span><i data-k="cited" />Cited</span><span><i data-k="changed" />Changed</span></p>
    </div>
  );
}
