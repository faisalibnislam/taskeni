/*
 * Every screen shown on /brand, coded in HTML: no screenshots. The app, sign-in and email are drawn to
 * sizes measured from the real thing (2026-12-30) on its sample workspace, and one set of markup gives
 * both themes. The home page reuses the site's own coded screens, because the home page does too.
 * Styles: ./screens.css (everything under .bs-*). Each screen is one image to assistive technology.
 */
import type { CSSProperties, ReactNode } from "react";
import { BoardScreen, PhoneScreen } from "@/site/landing/home/AppScreens";
import { COMPANY, COMPANY_ADDRESS } from "@/shared/company";
import { Icon } from "@/site/ui";
import "./screens.css";

type Theme = "light" | "dark";

/** Draws a fixed-size screen and scales it to its container with CSS alone. */
function Fit({ w, h, label, children }: { w: number; h: number; label: string; children: ReactNode }) {
  return (
    <div className="bs-fit" role="img" aria-label={label} style={{ "--w": `${w}px`, aspectRatio: `${w} / ${h}` } as CSSProperties}>
      <div className="bs-canvas" aria-hidden="true" style={{ width: w, height: h }}>{children}</div>
    </div>
  );
}

/* eslint-disable @next/next/no-img-element -- the logo files must be served byte for byte */
const Mark = ({ size }: { size: number }) => <img src="/brand/taskeni-mark.svg" alt="" width={size} height={size} style={{ display: "block", flex: "0 0 auto" }} />;
const Photo = ({ who, size = 24, square }: { who: string; size?: number; square?: boolean }) => (
  <img className="bs-photo" src={`/brand/people/${who}.jpg`} alt="" width={size} height={size} loading="lazy" style={{ width: size, height: size, borderRadius: square ? 4 : "50%" }} />
);
/** The mark and the drawn name, as sign-in shows them: the name takes the theme's text color. */
const Lockup = () => <span className="bs-lockup"><Mark size={32} /><span className="bs-wordmark" /></span>;
const EmailLogo = () => <img src="/brand/taskeni-logo.svg" alt="" width={110} height={30} style={{ display: "block", width: 110, height: 30 }} />;
/* eslint-enable @next/next/no-img-element */

/* ───────── the app ───────── */

const NAV: [string, string, string?][] = [["house", "Home"], ["circle-check", "My tasks", "10"], ["inbox", "Inbox", "1"], ["chart-column", "Reports"], ["users", "Team monitoring"], ["message-square", "Activities"]];
const BOARDS: [string, string, string, string][] = [["calendar", "Content calendar", "14", "#8CEAEE"], ["inbox", "Customer support", "5", "#90EBDF"], ["layout-grid", "Design studio", "4", "#9AEBCE"], ["users", "Hiring pipeline", "5", "#C1D9FF"], ["star", "Marketing campaigns", "4", "#B6DDFE"], ["flag", "Product launch", "6", "#A8EABD"]];

function SideTop() {
  return (
    <>
      <div className="bs-brand"><Mark size={26} /><span>Taskeni</span><Icon name="chevron-left" size={16} /></div>
      <div className="bs-ws"><Photo who="dana" square /><span>Taskeni Team</span><Icon name="chevron-down" size={14} /></div>
    </>
  );
}

function Sidebar({ active }: { active: string }) {
  return (
    <div className="bs-side">
      <div className="bs-side-a">
        <SideTop />
        <div className="bs-side-h">Taskeni Team</div>
        {NAV.map(([icon, name, n]) => <div key={name} className="bs-nav" data-on={name === active ? "" : undefined}><Icon name={icon} size={18} /><span>{name}</span>{n ? <i data-red={name === "Inbox" ? "" : undefined}>{n}</i> : null}</div>)}
      </div>
      <div className="bs-side-b">
        <div className="bs-side-h">Starred<Icon name="chevron-down" size={12} /></div>
        <div className="bs-side-note">Star boards to keep them here</div>
        <hr />
        <div className="bs-side-h">Boards<Icon name="chevron-down" size={12} /><Icon name="plus" size={16} /></div>
        {BOARDS.map(([icon, name, n, hex]) => <div key={name} className="bs-nav" data-on={name === active ? "" : undefined}><b style={{ background: hex }}><Icon name={icon} size={12} /></b><span>{name}</span><i>{n}</i></div>)}
        <div className="bs-nav"><Icon name="layout-grid" size={18} /><span>All boards</span></div>
      </div>
      <div className="bs-side-c">
        <div className="bs-side-h">Workspace</div>
        <div className="bs-nav"><Icon name="users" size={18} /><span>Members</span><i>8</i></div>
      </div>
    </div>
  );
}

function TopBar({ saved }: { saved?: boolean }) {
  return (
    <div className="bs-top">
      <div className="bs-search"><Icon name="search" size={16} /><span>Search</span><kbd>⌘K</kbd></div>
      {saved ? <span className="bs-saved"><Icon name="check" size={12} />Saved</span> : null}
      <span className="bs-btn bs-btn-keni"><Icon name="keni-ai" size={20} />Ask Keni AI</span>
      <span className="bs-btn bs-btn-main"><Icon name="plus" size={16} />Add a task</span>
      <span className="bs-me"><Photo who="dana" size={28} square /></span>
    </div>
  );
}

type Card = { label: string; title: string; flag?: string; due?: string; tone?: "soon" | "late"; who: string[]; check?: string; comments?: string };
const LABEL: Record<string, string> = { Social: "lavender", Docs: "green", Blog: "blue", Video: "peach", Newsletter: "yellow" };
const COLUMNS: [string, Card[]][] = [
  ["Ideas", [
    { label: "Social", title: "How teams use board templates", flag: "low", due: "Jan 8", who: ["priya"] },
    { label: "Docs", title: "Customer story: Northlight", who: ["amara"] },
    { label: "Blog", title: "Year-in-review post", flag: "low", who: ["marco"] },
    { label: "Video", title: "Short video: three views in 60 seconds", flag: "medium", due: "Jan 11", who: ["SA"] },
  ]],
  ["Drafting", [
    { label: "Docs", title: "September product notes", flag: "high", due: "Tomorrow", tone: "soon", who: ["marco", "dana"] },
    { label: "Docs", title: "Onboarding checklist copy", flag: "medium", due: "Jan 3", who: ["jun"] },
    { label: "Newsletter", title: "November newsletter", flag: "high", due: "Jan 2", tone: "soon", who: ["dana", "amara"], check: "2/4" },
    { label: "Social", title: "LinkedIn carousel: Timeline view", flag: "medium", due: "Jan 5", who: ["jun"] },
  ]],
  ["Editing", [
    { label: "Video", title: "Pricing page FAQ", flag: "urgent", due: "Yesterday", tone: "late", who: ["dana", "priya"], comments: "2" },
    { label: "Newsletter", title: "Permissions guide rewrite", flag: "medium", due: "Jan 2", tone: "soon", who: ["jun"] },
    { label: "Docs", title: "Help article: recurring tasks", flag: "medium", due: "Jan 1", tone: "soon", who: ["priya"], check: "1/3" },
  ]],
  ["Scheduled", [
    { label: "Blog", title: "Launch email for the calendar view", flag: "high", due: "Jan 1", tone: "soon", who: ["marco"] },
    { label: "Blog", title: "Launch post: native iPhone and iPad apps", flag: "high", due: "Tomorrow", tone: "soon", who: ["dana"], check: "3/3" },
    { label: "Video", title: "Release notes video", flag: "medium", due: "Jan 3", who: ["amara"] },
  ]],
];

function TaskCard({ c }: { c: Card }) {
  return (
    <div className="bs-card">
      <div className="bs-card-l"><span className="bs-label" data-tint={LABEL[c.label]}>{c.label}</span></div>
      <p>{c.title}</p>
      <div className="bs-card-f">
        {c.flag ? <span className="bs-flag" data-flag={c.flag}><Icon name="flag" size={12} /></span> : null}
        {c.due ? <span className="bs-due" data-tone={c.tone}><Icon name="calendar" size={12} />{c.due}</span> : null}
        <span className="bs-card-r">
          {c.comments ? <span><Icon name="message-square" size={14} />{c.comments}</span> : null}
          {c.check ? <span><Icon name="circle-check" size={14} />{c.check}</span> : null}
          <span className="bs-who">{c.who.map((w) => (w === "SA" ? <i key={w}>SA</i> : <Photo key={w} who={w} />))}</span>
        </span>
      </div>
    </div>
  );
}

const Tabs = () => <div className="bs-tabs">{["Board", "List", "Table", "Calendar", "Timeline", "Guide"].map((v, i) => <span key={v} data-on={i ? undefined : ""}>{v}</span>)}</div>;
const Chips = () => <>{["Mine", "Due this week", "Hide done"].map((c) => <span key={c} className="bs-pill">{c}</span>)}</>;
const BoardSearch = () => <div className="bs-search bs-search-b"><Icon name="search" size={16} /><span>Search this board</span></div>;
const Tools = () => <><span className="bs-btn bs-btn-s"><Icon name="filter" size={16} />Filter</span><span className="bs-btn bs-btn-s"><Icon name="rows-3" size={16} />Rows</span></>;

function Board({ docked }: { docked?: boolean }) {
  return (
    <>
      <div className="bs-title">
        <b style={{ background: "#8CEAEE" }}><Icon name="calendar" size={20} /></b>
        <strong>Content calendar</strong><Icon name="star" size={20} />
        <span className="bs-label" data-tint="green"><Icon name="users" size={12} />Workspace visible</span>
        <span className="bs-title-r"><span className="bs-btn bs-btn-s"><Icon name="user-plus" size={15} />Invite</span><span className="bs-btn bs-btn-q"><Icon name="sliders-horizontal" size={15} /></span><span className="bs-btn bs-btn-main bs-btn-s"><Icon name="plus" size={15} />New task</span></span>
      </div>
      <p className="bs-desc">Everything published under the Taskeni name, from first idea to live.</p>
      {docked
        ? <><div className="bs-tools"><Tabs /><span className="bs-gap" /><Tools /></div><div className="bs-tools bs-tools-2"><BoardSearch /><Chips /></div></>
        : <><div className="bs-tools"><Tabs /><BoardSearch /><Tools /></div><div className="bs-tools bs-tools-2"><Chips /></div></>}
      <div className="bs-cols">
        {COLUMNS.slice(0, docked ? 3 : 4).map(([name, cards]) => (
          <div key={name} className="bs-col">
            <div className="bs-col-h"><Icon name="grip-vertical" size={14} /><i /><b>{name}</b><span>{cards.length}</span><Icon name="plus" size={15} /><Icon name="ellipsis" size={15} /></div>
            {cards.map((c) => <TaskCard key={c.title} c={c} />)}
            <div className="bs-add"><Icon name="plus" size={14} />Add task</div>
          </div>
        ))}
      </div>
      <div className="bs-bar"><i style={{ width: docked ? "40.8%" : "62.6%" }} /></div>
    </>
  );
}

function KeniPanel() {
  return (
    <div className="bs-keni">
      <div className="bs-keni-h"><Icon name="keni-ai" size={22} /><span>New chat<Icon name="chevron-down" size={12} /></span><Icon name="maximize-2" size={14} /><Icon name="settings" size={14} /><Icon name="x" size={14} /></div>
      <div className="bs-keni-b">
        <Icon name="keni-ai" size={40} />
        <strong>Ask Keni AI about your work</strong>
        <p>Ask about the work you can see, or describe a change to tasks, boards, lists, or rules. Nothing changes until you click Apply.</p>
        {["What’s overdue for me this week?", "Move everything tagged launch to next Monday", "Set up a board for our product launch"].map((q) => <span key={q}>{q}</span>)}
      </div>
      <div className="bs-keni-f"><div>Ask Keni AI, or describe a change…</div><span>Enter to ask · Shift+Enter for a new line<b><Icon name="keni-ai" size={14} />Ask</b></span></div>
    </div>
  );
}

function App({ theme = "light", active, saved, keni, children }: { theme?: Theme; active: string; saved?: boolean; keni?: boolean; children: ReactNode }) {
  return (
    <div className="bs-app" data-bs={theme}>
      <Sidebar active={active} />
      <div className="bs-main" style={keni ? { right: 444 } : undefined}><TopBar saved={saved} />{children}</div>
      {keni ? <KeniPanel /> : null}
    </div>
  );
}

export const BoardShot = ({ theme = "light" }: { theme?: Theme }) => (
  <Fit w={1440} h={900} label={`A content calendar board in Taskeni, ${theme} theme`}><App theme={theme} active="Content calendar" saved><Board /></App></Fit>
);
export const KeniShot = () => (
  <Fit w={1440} h={900} label="The Keni AI panel open beside a board"><App active="Content calendar" saved keni><Board docked /></App></Fit>
);

/** Keni AI's panel alone. */
export const KeniPanelShot = () => <Fit w={400} h={580} label="The Keni AI panel"><div className="bs-solo" data-bs="light"><KeniPanel /></div></Fit>;
export const IPhoneShot = () => <Fit w={300} h={620} label="Taskeni on iPhone"><PhoneScreen /></Fit>;
/** The board's view switch at full size. */
export const ViewTabs = () => <span className="bs-solo-tabs" data-bs="light"><Tabs /></span>;

/* ───────── the app's Home ───────── */

const WEEK: [string, string, number, string][] = [["Today", "30", 1, "#1E2120"], ["Thu", "31", 4, "#A9D0D4"], ["Fri", "1", 1, "#A9D0D4"], ["Sat", "2", 1, "#B4BCB6"], ["Sun", "3", 0, ""], ["Mon", "4", 0, ""], ["Tue", "5", 0, ""]];
const Seg = ({ items, className = "" }: { items: string[]; className?: string }) => <div className={`bs-seg ${className}`}>{items.map((t, i) => <span key={t} data-on={i ? undefined : ""}>{t}</span>)}</div>;

export function DashboardShot() {
  return (
    <Fit w={1440} h={900} label="Taskeni’s Home screen">
      <App active="Home">
        <div className="bs-home">
          <div className="bs-tile bs-glance">
            <div className="bs-tile-h">At a glance<span className="bs-btn bs-btn-keni bs-btn-xs"><Icon name="keni-ai" size={16} />Catch me up</span></div>
            <svg viewBox="0 0 252 200" width="252" height="200">
              <path d="M35 191A105 105 0 1 1 217 191" fill="none" stroke="#1E2120" strokeOpacity=".16" strokeWidth="19" strokeLinecap="round" />
              <path d="M35 191A105 105 0 1 1 217 191" fill="none" stroke="#1E2120" strokeWidth="19" strokeLinecap="round" pathLength="100" strokeDasharray="62 100" />
              <circle cx="176.6" cy="46.5" r="5.5" fill="#FFFFFF" />
            </svg>
            <div className="bs-num"><b>62<i>%</i></b>16 of 26 done</div>
            <div className="bs-legend"><span><i />16 done</span><span><i />10 open</span></div>
            <div className="bs-stat"><Icon name="triangle-alert" size={14} />Overdue<b>2 tasks</b></div>
            <div className="bs-stat"><Icon name="calendar" size={14} />Due in 7 days<b>7 tasks</b></div>
          </div>
          <div className="bs-tile">
            <div className="bs-tile-h">Your tasks<span className="bs-cl"><span data-on=""><Icon name="layout-grid" size={13} />Cards</span><span><Icon name="list" size={13} />List</span></span><span className="bs-more">See all<Icon name="arrow-right" size={14} /></span></div>
            <Seg items={["All", "Overdue", "Due soon", "No date"]} className="bs-seg-4" />
            <div className="bs-deck"><i /><i />
              <div>
                <div className="bs-deck-t"><span>Overdue · 2 days</span>1 of 9<em><Icon name="chevron-left" size={14} /></em><em><Icon name="chevron-right" size={14} /></em></div>
                <strong>Fix the password-reset redirect</strong><p>Customer support · due Dec 28</p>
                <div className="bs-deck-b"><b><Icon name="check" size={14} />Mark done</b><span>Open</span></div>
              </div>
            </div>
            {[["Pricing page FAQ", "Dec 29", "#C68577"], ["Release checklist for v2.4", "Dec 30", "#7A6400"]].map(([t, d, c]) => <div key={t} className="bs-line"><i style={{ background: c }} />{t}<span>{d}</span></div>)}
          </div>
          <div className="bs-tile">
            <div className="bs-tile-h">Inbox<i className="bs-red">1</i><span className="bs-more bs-more-r">Open Inbox<Icon name="arrow-right" size={14} /></span></div>
            <div className="bs-in"><b>Pricing page FAQ</b><div><Photo who="priya" /><span><strong>Priya Nair mentioned you</strong><q>Support gets the seat question every week. Can we lead with it?</q></span><small>just now</small><i /></div></div>
            <div className="bs-in"><b style={{ fontWeight: 500 }}>Release checklist for v2.4</b><div><Photo who="amara" /><span>Amara Okafor assigned you</span><small>20 hours ago</small></div></div>
          </div>
        </div>
        <div className="bs-home bs-home-2">
          <div className="bs-tile">
            <div className="bs-tile-h">My week ahead<small>Next 7 days</small><span className="bs-late"><Icon name="triangle-alert" size={14} />2 overdue</span></div>
            <div className="bs-week">{WEEK.map(([d, n, v, c]) => <span key={d} data-on={d === "Today" ? "" : undefined}>{v ? <b>{v}</b> : null}<i style={{ height: v ? v * 24.25 : 2, background: c || undefined }} />{d}<small>{n}</small></span>)}</div>
          </div>
          <div className="bs-tile"><div className="bs-tile-h">Waiting on me<Icon name="info" size={14} /></div><Seg items={["Holding up\u2002 0", "To sign off\u2002 0"]} className="bs-seg-2" /><div className="bs-empty"><span><Icon name="circle-check" size={18} /></span>None of your tasks is holding anyone up.</div></div>
          <div className="bs-tile"><div className="bs-tile-h">Done lately<Icon name="info" size={14} /></div></div>
          <div className="bs-tile"><div className="bs-tile-h">My track record<Icon name="info" size={14} /></div></div>
        </div>
      </App>
    </Fit>
  );
}

/* ───────── sign-in ───────── */

const Google = () => <svg width="18" height="18" viewBox="0 0 48 48"><path fill="#EA4335" d="M24 9.5c3.54 0 6.71 1.22 9.21 3.6l6.85-6.85C35.9 2.38 30.47 0 24 0 14.62 0 6.51 5.38 2.56 13.22l7.98 6.19C12.43 13.72 17.74 9.5 24 9.5z" /><path fill="#4285F4" d="M46.98 24.55c0-1.57-.15-3.09-.38-4.55H24v9.02h12.94c-.58 2.96-2.26 5.48-4.78 7.18l7.73 6c4.51-4.18 7.09-10.36 7.09-17.65z" /><path fill="#FBBC05" d="M10.53 28.59c-.48-1.45-.76-2.99-.76-4.59s.27-3.14.76-4.59l-7.98-6.19C.92 16.46 0 20.12 0 24c0 3.88.92 7.54 2.56 10.78l7.97-6.19z" /><path fill="#34A853" d="M24 48c6.48 0 11.93-2.13 15.89-5.81l-7.73-6c-2.15 1.45-4.92 2.3-8.16 2.3-6.26 0-11.57-4.22-13.47-9.91l-7.98 6.19C6.51 42.62 14.62 48 24 48z" /></svg>;
const Apple = () => <svg width="16" height="18" viewBox="0 0 384 512" fill="currentColor"><path d="M318.7 268.7c-.2-36.7 16.4-64.4 50-84.8-18.8-26.9-47.2-41.7-84.7-44.6-35.5-2.8-74.3 20.7-88.5 20.7-15 0-49.4-19.7-76.4-19.7C63.3 141.2 4 184.8 4 273.5q0 39.3 14.4 81.2c12.8 36.7 59 126.7 107.2 125.2 25.2-.6 43-17.9 75.8-17.9 31.8 0 48.3 17.9 76.4 17.9 48.6-.7 90.4-82.5 102.6-119.3-65.2-30.7-61.7-90-61.7-91.9zm-56.6-164.2c27.3-32.4 24.8-61.9 24-72.5-24.1 1.4-52 16.4-67.9 34.9-17.5 19.8-27.8 44.3-25.6 71.9 26.1 2 49.9-11.4 69.5-34.3z" /></svg>;

export function SignInShot() {
  return (
    <Fit w={720} h={700} label="Taskeni’s sign-in page">
      <div className="bs-signin" data-bs="light">
        <Lockup />
        <div className="bs-form">
          <strong>Sign in to Taskeni</strong><p>Welcome back.</p>
          <span className="bs-oauth"><Google />Continue with Google</span>
          <span className="bs-oauth bs-oauth-a"><Apple />Continue with Apple</span>
          <div className="bs-or">or</div>
          <label>Email</label><div className="bs-field">you@company.com</div>
          <label>Password</label><div className="bs-field">Your password</div>
          <u>Forgot password?</u>
          <span className="bs-submit">Sign in</span>
        </div>
        <p className="bs-new">New to Taskeni?&ensp;<u>Create an account</u></p>
      </div>
    </Fit>
  );
}

/* ───────── email ───────── */

const Task = ({ t, m }: { t: string; m: string }) => <div className="bs-e-task"><b>{t}</b>{m}</div>;

export function EmailShot() {
  return (
    <Fit w={640} h={905} label="A Taskeni daily digest email">
      <div className="bs-email">
        <div className="bs-e-card">
          <div className="bs-e-head"><EmailLogo /></div>
          <div className="bs-e-body">
            <small>Thursday, November 5</small><strong>Good morning, Sam</strong>
            <p>Here’s what needs you today: <b>1 overdue, 2 due today, 1 update</b>.</p>
            <h6>Overdue · 1</h6><Task t="Fix signup form validation on Safari" m="WEB-138 · Website · Nov 3" />
            <h6>Due today · 2</h6><Task t="Redesign the pricing page hero" m="WEB-142 · Website · 3:00 PM" /><Task t="Renew the SSL certificate" m="OPS-21 · Operations" />
            <h6>For you since yesterday · 1</h6><Task t="Maya Chen mentioned you in a comment" m="WEB-140 Write launch announcement" />
            <span className="bs-e-btn">Open Taskeni</span>
          </div>
        </div>
        <div className="bs-e-foot">
          <p>Your daily digest: one email a day, only when there’s something to report.</p>
          <p><u>Email settings</u> · <u>Unsubscribe</u> · <u>Help</u> · <u>Privacy</u> · <u>Terms</u></p>
          <p>© 2026 {COMPANY.name} · <u>support@taskeni.app</u></p>
          <p>Taskeni is operated by {COMPANY.name}, {COMPANY_ADDRESS}.</p>
        </div>
      </div>
    </Fit>
  );
}

/* ───────── the website ───────── */

const SiteBar = () => (
  <div className="bs-site-bar">
    <span className="bs-site-l"><span>Features<Icon name="chevron-down" size={14} strokeWidth={2} /></span><span>Keni AI</span><span>Pricing</span></span>
    <span className="bs-site-b"><Mark size={26} />Taskeni</span>
    <span className="bs-site-r"><span className="bs-site-btn">Sign in</span><span className="bs-site-btn bs-site-sun">Start free</span></span>
  </div>
);
const SitePill = () => (
  <div className="bs-site-pill"><span className="bs-site-btn">Menu<Icon name="chevron-down" size={14} strokeWidth={2} /></span><Mark size={26} /><span className="bs-site-btn bs-site-sun">Start free</span></div>
);
/** A coded screen at `scale` inside a box of its scaled size. */
const Mini = ({ w, h, scale, children }: { w: number; h: number; scale: number; children: ReactNode }) => <div style={{ width: w * scale, height: h * scale, overflow: "hidden" }}><div style={{ width: w, height: h, transform: `scale(${scale})`, transformOrigin: "0 0" }}>{children}</div></div>;

export const HomePageShot = () => (
  <Fit w={1440} h={900} label="Taskeni’s home page: a dark panel with the headline, a phone and a board">
    <div className="bs-site">
      <SiteBar />
      <div className="bs-hero">
        <div className="bs-hero-win"><Mini w={1440} h={900} scale={0.6757}><BoardScreen height={undefined} /></Mini></div>
        <div className="bs-hero-phone"><Mini w={300} h={620} scale={0.7135}><PhoneScreen /></Mini></div>
        <strong>Task management<br />for the whole team</strong>
        <p>Boards, five views and Keni AI, on every screen. Free for up to 10 members.</p>
      </div>
    </div>
  </Fit>
);

export const PhonePageShot = () => (
  <Fit w={390} h={776} label="Taskeni’s home page on a phone">
    <div className="bs-site bs-site-m">
      <SitePill />
      <div className="bs-hero">
        <div className="bs-hero-win"><Mini w={1440} h={900} scale={0.38125}><BoardScreen height={undefined} /></Mini></div>
        <div className="bs-hero-phone"><Mini w={300} h={620} scale={0.497}><PhoneScreen /></Mini></div>
        <strong>Task management<br />for the whole team</strong>
        <p>Boards, five views and Keni AI, on every screen. Free for up to 10 members.</p>
      </div>
    </div>
  </Fit>
);

/* ───────── the logo in place, at real size ───────── */

/** One 360 × 120 corner of a real screen, drawn 1:1. */
export function LogoPlace({ place }: { place: "header" | "phone" | "sidebar" | "sidebar-dark" | "signin" | "signin-dark" | "email" }) {
  const theme: Theme = place.endsWith("-dark") ? "dark" : "light";
  if (place === "header") return <div className="bs-place bs-place-site"><span className="bs-site-b"><Mark size={26} />Taskeni</span><i /></div>;
  if (place === "phone") return <div className="bs-place bs-place-site"><SitePill /><i /></div>;
  if (place === "email") return <div className="bs-place bs-place-email"><div><EmailLogo /></div></div>;
  if (place.startsWith("signin")) return <div className="bs-place bs-place-signin" data-bs={theme}><Lockup /><i /></div>;
  return <div className="bs-place bs-place-side" data-bs={theme}><div className="bs-side"><div className="bs-side-a"><SideTop /></div></div><div className="bs-top"><div className="bs-search"><Icon name="search" size={16} /><span>Search</span></div></div></div>;
}
