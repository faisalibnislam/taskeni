"use client";

/*
 * What the paid plans add, as the app itself: five tabs beside a desktop window that shows each
 * feature on the home page's sample workspace (the Content calendar board from
 * ../home/AppScreens.jsx, with the feature's own panel drawn over it). The words in each panel are
 * the app's own (Automations.jsx, Reports.jsx, ShareDialog.jsx, AssistantPanel.jsx, AuditTab.jsx and
 * src/shared/audit.ts); the people and numbers are sample data.
 *
 * Like the Keni AI card on the home page, it tours by itself while on screen and stops on the tab a
 * visitor picks. With prefers-reduced-motion nothing moves: each panel shows its finished state.
 */
import { useEffect, useRef, useState, type KeyboardEvent, type ReactNode } from "react";
import { PLANS } from "@/shared/plans";
import { Icon } from "@/site/ui";
import { useReducedMotion } from "../bits";
import { BoardScreen, DesktopWindow, KeniDesk } from "../home/AppScreens";

const fmt = (n: number) => n.toLocaleString("en-US");
const TOUR_MS = 7000;

const PEOPLE: Record<string, [string, string, string]> = {
  DF: ["Dana Fisk", "green", "dana"], PN: ["Priya Nair", "green", "priya"], MR: ["Marco Ruiz", "lavender", "marco"],
  AO: ["Amara Okafor", "peach", "amara"], JW: ["Jun Wei", "yellow", "jun"], OH: ["Omar Haddad", "blue", "omar"],
};
function Av({ w }: { w: string }) {
  return (
    <span className="pzm-av" style={{ background: `var(--tint-${PEOPLE[w][1]}-solid)` }}>
      {w}
      {/* eslint-disable-next-line @next/next/no-img-element */}
      <img src={`/brand/people/${PEOPLE[w][2]}.jpg`} alt="" loading="lazy" />
    </span>
  );
}

/** A step counter for a panel's little story: advances every `ms` while `run`, else rests on `rest`. */
function useSteps(count: number, ms: number, run: boolean, rest = count - 1) {
  const [i, setI] = useState(0);
  useEffect(() => {
    if (!run) return undefined;
    const id = setInterval(() => setI((x) => (x + 1) % count), ms);
    return () => clearInterval(id);
  }, [run, count, ms]);
  return run ? i : rest;
}

/* ───────── the panels ───────── */

const RULES = [
  { name: "Review handoff", text: "When a task moves to Editing: assign Dana Fisk, set due in 2 days.", runs: 14, task: "November newsletter" },
  { name: "Nudge stalled reviews", text: "When a task sits in Editing for 3 days: notify assignees.", runs: 5, task: "Permissions guide rewrite" },
  { name: "Escalate overdue work", text: "When a task passes its due date: set priority urgent, notify assignees.", runs: 3, task: "Pricing page FAQ" },
  { name: "Tell the requester it’s done", text: "When a task is completed: notify creator.", runs: 22, task: "October changelog" },
];

function Automations({ run }: { run: boolean }) {
  const hot = useSteps(RULES.length, 1700, run, 0);
  return (
    <>
      <div className="pzm-scrim" />
      <aside className="pzm-drawer pzm-card">
        <div className="pzm-dh">
          <span className="pzm-dic"><Icon name="zap" size={18} /></span>
          <div><b>Automations</b><span>Content calendar</span></div>
          <span className="pzm-btn pzm-btn-ink"><Icon name="plus" size={14} />New rule</span>
        </div>
        <p className="pzm-note">Rules run on their own when something happens on this board. Each rule can do up to 3 things.</p>
        {RULES.map((r, i) => (
          <div key={r.name} className="pzm-rule" data-hot={hot === i ? "" : undefined}>
            <div className="pzm-rule-top"><Icon name="zap" size={14} /><b>{r.name}</b><span className="pzm-switch" /></div>
            <p>{r.text}</p>
            <small>{hot === i ? `Ran ${r.runs + 1} times · last just now, on “${r.task}”` : `Ran ${r.runs} times · last ${i + 2} hours ago`}</small>
          </div>
        ))}
      </aside>
    </>
  );
}

const CYCLE = [4.2, 3.8, 5.1, 4.6, 3.9, 3.4, 4.8, 3.6, 3.1, 3.5, 2.9, 3.2];
const THROUGHPUT = [4, 6, 5, 7, 6, 8, 5, 7, 9, 6, 8, 7];
const OVERDUE = [7, 6, 6, 5, 6, 4, 5, 4, 3, 4, 3, 3];
const COLUMNS: [string, number][] = [["Ideas", 2.1], ["Drafting", 3.4], ["Editing", 4.8], ["Scheduled", 1.6]];

function Bars({ values, color }: { values: number[]; color: string }) {
  const max = Math.max(...values);
  return (
    <div className="pzm-bars">
      {values.map((v, i) => <i key={i} style={{ height: `${(v / max) * 100}%`, background: color, animationDelay: `${i * 35}ms` }} />)}
    </div>
  );
}

function Chart({ title, stats, children }: { title: string; stats: [string, string][]; children: ReactNode }) {
  return (
    <div className="pzm-chart">
      <div className="pzm-chart-h">{title}<span className="pzm-btn"><Icon name="download" size={12} />CSV</span></div>
      <div className="pzm-stats">{stats.map(([k, v]) => <div key={k}><span>{k}</span><b>{v}</b></div>)}</div>
      {children}
    </div>
  );
}

function Reports() {
  const done = THROUGHPUT.reduce((a, b) => a + b, 0);
  return (
    <div className="pzm-page">
      <div className="pzm-ph">
        <h3>Reports</h3>
        <span className="pzm-seg"><span data-on="">Overview</span><span>Timesheet</span></span>
        <span className="pzm-seg"><span>4 weeks</span><span data-on="">12 weeks</span><span>26 weeks</span></span>
      </div>
      <div className="pzm-filters">
        <span className="pzm-btn">All boards<Icon name="chevron-down" size={13} /></span>
        <span className="pzm-btn">Anyone<Icon name="chevron-down" size={13} /></span>
        <span className="pzm-btn">Any label<Icon name="chevron-down" size={13} /></span>
      </div>
      <div className="pzm-grid">
        <Chart title="Cycle time" stats={[["Median, latest week with completions", "3.2 days"], ["85th percentile", "6.5 days"]]}>
          <Bars values={CYCLE} color="#A9D0D4" />
        </Chart>
        <Chart title="Throughput" stats={[["Completed in this period", String(done)], ["Weekly average", String(Math.round((done / THROUGHPUT.length) * 10) / 10)]]}>
          <Bars values={THROUGHPUT} color="#B4D18E" />
        </Chart>
        <Chart title="Time in each column" stats={[["Longest wait", "Editing"]]}>
          <div className="pzm-cols">
            {COLUMNS.map(([n, d], i) => (
              <div key={n}><span>{n}</span><i style={{ width: `${(d / 4.8) * 100}%`, background: n === "Editing" ? "#E9A58C" : "#E3E7E4", animationDelay: `${i * 60}ms` }} /><b>{d} days</b></div>
            ))}
          </div>
        </Chart>
        <Chart title="Overdue trend" stats={[["Overdue now", String(OVERDUE[OVERDUE.length - 1])], ["At the start of the period", String(OVERDUE[0])]]}>
          <Bars values={OVERDUE} color="#F0CDBF" />
        </Chart>
      </div>
    </div>
  );
}

function Share({ run }: { run: boolean }) {
  // 0 the form, 1 Create link pressed, 2 the new link, 3 copied
  const step = useSteps(4, 1500, run, 2);
  return (
    <>
      <div className="pzm-scrim" />
      <div className="pzm-dialog pzm-card">
        <h4>Share with clients · Content calendar</h4>
        <p>Read-only, no sign-in. Never shows comments, files or descriptions.</p>
        <div>
          <div className="pzm-k" style={{ marginBottom: 8 }}>Link expires after</div>
          <span className="pzm-seg"><span>7 days</span><span data-on="">30 days</span><span>90 days</span><span>Never</span></span>
        </div>
        <div className="pzm-check"><span className="pzm-box" data-on=""><Icon name="check" size={12} strokeWidth={2.6} /></span><div><b>Show assignee names</b><span>First names only.</span></div></div>
        <div className="pzm-check"><span className="pzm-box" /><div><b>Show the board guide</b><span>Visitors can read it, with the list and label legend.</span></div></div>
        <div><span className="pzm-btn pzm-btn-ink" data-press={step === 1 ? "" : undefined}><Icon name="link" size={14} />Create link</span></div>
        {step >= 2 ? (
          <div className="pzm-secret pzm-in">
            <code>app.taskeni.app/s/k3J9fQ2xWm8a</code>
            <span className="pzm-btn" data-done={step === 3 ? "" : undefined}><Icon name={step === 3 ? "check" : "copy"} size={13} />{step === 3 ? "Copied" : "Copy"}</span>
          </div>
        ) : null}
        <div>
          <div className="pzm-k">Active links</div>
          <div className="pzm-links" style={{ marginTop: 8 }}>
            <div className="pzm-link"><Icon name="link" size={15} /><div><b>…/s/Hq7c…</b><span>Created Nov 2 · expires Dec 2 · 41 views · shows names</span></div><span className="pzm-btn">Revoke</span></div>
          </div>
        </div>
      </div>
      {step === 3 ? <div className="pzm-toast"><Icon name="circle-check" size={16} />Link copied</div> : null}
    </>
  );
}

const CHAT = [
  { ask: "What slipped this week?", answer: "Two tasks need a look. Pricing page FAQ was due yesterday and is marked urgent. November newsletter is due Nov 21 with 2 of 4 checklist items done.", used: "1.2" },
  { ask: "Turn these notes into tasks: send the test email, check the links, book the video edit.", answer: "Here are 3 tasks for Drafting, ready to add when you click Apply.", used: "0.4" },
  { ask: "Write the weekly recap for the team.", answer: "This week the team published 2 posts, moved 3 tasks into Scheduled and closed the October changelog. Editing is the slowest column, with tasks waiting about 5 days.", used: "6.1" },
];

function Credits({ run }: { run: boolean }) {
  // Each exchange appears in turn; the latest one's credits are marked.
  const step = useSteps(CHAT.length + 1, 1500, run, CHAT.length);
  const shown = Math.max(1, Math.min(step, CHAT.length));
  return (
    <KeniDesk height={900}>
      <div className="pzm-keni">
        <div className="pzm-keni-top">
          {/* eslint-disable-next-line @next/next/no-img-element */}
          <img src="/brand/keni-ai-mark.svg" alt="" width={20} height={20} />
          <b>Keni AI</b><span>Content calendar</span><kbd>esc</kbd>
        </div>
        <div className="pzm-keni-body">
          {CHAT.slice(0, shown).map((c, i) => (
            <div key={c.ask} className="pzm-in" style={{ display: "flex", flexDirection: "column", gap: 12 }}>
              <div className="pzm-ask"><span>{c.ask}</span><Av w="DF" /></div>
              <div className="pzm-answer">
                {/* eslint-disable-next-line @next/next/no-img-element */}
                <img src="/brand/keni-ai-mark.svg" alt="" width={22} height={22} />
                <div><p>{c.answer}</p><span className="pzm-used" data-hot={i === shown - 1 ? "" : undefined}>Used {c.used} Keni AI credits.</span></div>
              </div>
            </div>
          ))}
        </div>
        <div className="pzm-keni-foot">
          <div className="pzm-input">Ask about your boards, or type / for actions</div>
          <p>Nothing changes until you click Apply.</p>
        </div>
      </div>
    </KeniDesk>
  );
}

const AUDIT: { when: string; who: string; what: ReactNode; area: string; via: string }[] = [
  { when: "Just now", who: "DF", what: <>created a read-only share link for <em>“Content calendar”</em>, expiring in 30 days</>, area: "Boards, sharing and rules", via: "Taskeni app" },
  { when: "12 min ago", who: "PN", what: <>changed <b>Marco Ruiz</b>’s role from Member to Admin</>, area: "People and invitations", via: "Taskeni app" },
  { when: "1 hour ago", who: "OH", what: <>created the board <em>“Q1 launch”</em></>, area: "Boards, sharing and rules", via: "AI assistant (MCP)" },
  { when: "Today, 9:14", who: "AO", what: <>made the board <em>“Hiring pipeline”</em> visible to only invited people</>, area: "Boards, sharing and rules", via: "Taskeni app" },
  { when: "Yesterday", who: "DF", what: <>invited sam@northlight.co as Guest to <em>“Content calendar”</em></>, area: "People and invitations", via: "Taskeni app" },
  { when: "Yesterday", who: "JW", what: <>turned on the request form on <em>“Customer support”</em></>, area: "Boards, sharing and rules", via: "Taskeni app" },
  { when: "Nov 16", who: "MR", what: <>archived the board <em>“Marketing campaigns”</em></>, area: "Boards, sharing and rules", via: "REST API" },
];

function Audit({ run }: { run: boolean }) {
  // The newest entries arrive at the top, one at a time.
  const step = useSteps(4, 1700, run, 3);
  const from = 3 - step;
  return (
    <div className="pzm-page">
      <div className="pzm-ph">
        <h3>Audit log</h3>
        <span className="pzm-btn" style={{ marginLeft: "auto" }}><Icon name="download" size={13} />Export CSV</span>
      </div>
      <div className="pzm-filters">
        <span className="pzm-btn">Everything<Icon name="chevron-down" size={13} /></span>
        <span className="pzm-btn">Anyone<Icon name="chevron-down" size={13} /></span>
      </div>
      <div className="pzm-audit">
        <div className="pzm-audit-h"><span>When</span><span>What happened</span><span>Area</span><span>Via</span></div>
        {AUDIT.slice(from).map((r, i) => (
          <div key={r.when + r.who} className="pzm-audit-r" data-new={run && i === 0 && from < 3 ? "" : undefined}>
            <span>{r.when}</span>
            <div><Av w={r.who} /><span><b>{PEOPLE[r.who][0]}</b> {r.what}</span></div>
            <span>{r.area}</span>
            <span>{r.via}</span>
          </div>
        ))}
      </div>
    </div>
  );
}

/* ───────── the tour ───────── */

type Tab = { id: string; icon: string; title: string; body: string; plans: string; label: string; scene: (run: boolean) => ReactNode };

const TABS: Tab[] = [
  {
    id: "automations", icon: "zap", title: "Board automations", plans: "Pro and Business",
    body: "Rules that assign, label, move, date or nudge a task when it changes list, gets a label, finishes its checklist or runs late.",
    label: "Taskeni's Automations panel on the Content calendar board, with four rules and how often each has run",
    scene: (run) => <Automations run={run} />,
  },
  {
    id: "reports", icon: "chart-column", title: "Reports", plans: "Pro and Business",
    body: "Cycle time, throughput, time in each column and the overdue trend, for one board or all of them, over 4, 12 or 26 weeks.",
    label: "Taskeni's Reports page with cycle time, throughput, time in each column and the overdue trend over 12 weeks",
    scene: () => <Reports />,
  },
  {
    id: "share", icon: "link", title: "Read-only share links", plans: "Pro and Business",
    body: "Show a client one board without an account. Names and the board guide are up to you, and links can expire or be revoked.",
    label: "Taskeni's Share with clients dialog: link expiry, optional names and guide, a new link being copied",
    scene: (run) => <Share run={run} />,
  },
  {
    id: "credits", icon: "keni-ai", title: "More Keni AI credits", plans: "Pro and Business",
    body: `${fmt(PLANS.pro.aiCreditsPerMember)} credits per member a month on Pro and ${fmt(PLANS.business.aiCreditsPerMember)} on Business, pooled across the workspace. Free has ${fmt(PLANS.free.aiCreditsPerWorkspace)} a workspace.`,
    label: "Keni AI docked beside a board, with the credits each answer used",
    scene: (run) => <Credits run={run} />,
  },
  {
    id: "audit", icon: "file-text", title: "Audit log", plans: "Business",
    body: "Who changed people, boards, sharing and integrations, and whether it came from the app, the API or an AI assistant. Export it as CSV.",
    label: "Taskeni's Audit log with recent changes to people and boards, their area and where they came from",
    scene: (run) => <Audit run={run} />,
  },
];

export function PaidTour() {
  const ref = useRef<HTMLDivElement>(null);
  const strip = useRef<HTMLDivElement>(null);
  const reduce = useReducedMotion();
  const [on, setOn] = useState(false);
  const [i, setI] = useState(0);
  const [held, setHeld] = useState(false);
  const [t, setT] = useState(0);

  useEffect(() => {
    const el = ref.current;
    if (!el || typeof IntersectionObserver === "undefined") return undefined;
    const io = new IntersectionObserver(([e]) => setOn(e.isIntersecting), { threshold: 0.25 });
    io.observe(el);
    return () => io.disconnect();
  }, []);

  // Tour: each tab for TOUR_MS, then the next, until a visitor picks one.
  useEffect(() => {
    if (reduce || !on || held) return undefined;
    const start = performance.now();
    const id = setInterval(() => {
      const now = performance.now() - start;
      if (now >= TOUR_MS) { setT(0); setI((x) => (x + 1) % TABS.length); } else setT(now);
    }, 60);
    return () => clearInterval(id);
  }, [i, on, reduce, held]);

  // On phones the tabs are one scrolling row: keep the current one in view (sideways only).
  useEffect(() => {
    const row = strip.current;
    const el = row?.children[i] as HTMLElement | undefined;
    if (!row || !el || row.scrollWidth <= row.clientWidth) return;
    const left = el.offsetLeft - row.offsetLeft;
    if (left < row.scrollLeft || left + el.offsetWidth > row.scrollLeft + row.clientWidth) row.scrollTo({ left: Math.max(0, left - 16), behavior: reduce ? "auto" : "smooth" });
  }, [i, reduce]);

  const pick = (k: number) => { setI(k); setT(0); setHeld(true); };
  const onKey = (e: KeyboardEvent) => {
    const d = e.key === "ArrowDown" || e.key === "ArrowRight" ? 1 : e.key === "ArrowUp" || e.key === "ArrowLeft" ? -1 : 0;
    if (!d) return;
    e.preventDefault();
    const k = (i + d + TABS.length) % TABS.length;
    pick(k);
    document.getElementById(`pz-tab-${TABS[k].id}`)?.focus();
  };

  const tab = TABS[i];
  const run = on && !reduce;
  return (
    <div className="pz-tour" ref={ref}>
      <div className="pz-tabs" ref={strip} role="tablist" aria-label="What paid plans add" aria-orientation="vertical" onKeyDown={onKey}>
        {TABS.map((x, k) => (
          <button key={x.id} id={`pz-tab-${x.id}`} type="button" role="tab" aria-selected={k === i} aria-controls="pz-shot" tabIndex={k === i ? 0 : -1} className="pz-tab" onClick={() => pick(k)}>
            <span className="pz-tab-ic"><Icon name={x.icon} size={16} /></span>
            <b>{x.title}</b>
            <span className="pz-tab-body">{x.body}</span>
            <span className="pz-tab-plan">{x.plans}</span>
            {k === i && run && !held ? <span className="pz-tab-bar" style={{ transform: `scaleX(${Math.min(1, t / TOUR_MS)})` }} /> : null}
          </button>
        ))}
      </div>
      <div className="pz-shot" id="pz-shot" role="tabpanel" aria-labelledby={`pz-tab-${tab.id}`}>
        <DesktopWindow label={tab.label}>
          <div className="as pzm" key={tab.id}>
            <BoardScreen live={false} height={900} />
            <div style={{ position: "absolute", inset: 0 }}>{tab.scene(run)}</div>
          </div>
        </DesktopWindow>
        <p className="pz-shot-cap"><b>{tab.title} · {tab.plans}</b>{tab.body}</p>
      </div>
    </div>
  );
}
