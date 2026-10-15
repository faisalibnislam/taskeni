/* Generated from Taskeni Landing.dc.html by scripts/convert-dc.mjs. Edit the generator or regenerate rather than hand-editing structure. */
/* eslint-disable */
import { Fragment } from 'react';
import { DS } from '@/ds';
import { AppMock } from '@/site/AppMock';
import './hover.css';

export default function LandingView({ v }) {
  return (
    <div style={{ minHeight: "100vh", background: "#F5F4E9", overflowX: "clip" }}>
      <div aria-hidden="true" style={{ position: "fixed", left: "0", top: "0", zIndex: "60", height: "3px", width: "100%", transformOrigin: "left", transform: "scaleX(0)", background: "#1B1A14" }} data-progress="" />
      
      <header id="top" style={{ maxWidth: "1180px", margin: "0 auto", padding: "124px 24px 0", textAlign: "left" }}>
        <div style={{ display: "flex", flexWrap: "wrap", alignItems: "flex-end", justifyContent: "space-between", gap: "24px 40px" }}>
          <h1 data-reveal="" style={{ flex: "1 1 340px", margin: "0", maxWidth: "13ch", font: "300 clamp(40px, 5.6vw, 76px)/1.02 var(--font-display)", letterSpacing: "-0.035em", textWrap: "balance" }}>
            Your team's work, on one board everyone reads.
          </h1>
          <div style={{ flex: "0 1 380px", minWidth: "260px", paddingBottom: "6px" }}>
            <p data-reveal="" style={{ margin: "0", maxWidth: "44ch", font: "400 17px/1.55 var(--font-core)", color: "#5B5847", textWrap: "pretty" }}>
              Taskeni is task management for teams of 3 to 50. Boards, lists, tables, and timelines in one app, with subtasks, time tracking, and reminders included. Free to start, about a minute to set up.
            </p>
            <div data-reveal="" style={{ display: "flex", gap: "10px", justifyContent: "flex-start", flexWrap: "wrap", marginTop: "24px" }}>
              <a href="https://app.taskeni.app/signup" style={{ display: "inline-flex", alignItems: "center", gap: "8px", height: "48px", padding: "0 22px", borderRadius: "12px", background: "#1B1A14", color: "#F5F4E9", font: "var(--weight-medium) 16px/1 var(--font-core)", textDecoration: "none" }} className={"tklandingh7"}>
                Start free, no card needed{" "}
                <DS.Icon name="arrow-right" size={16} color="#F5F4E9" />
              </a>
              <a href="https://app.taskeni.app/signin" style={{ display: "inline-flex", alignItems: "center", gap: "8px", height: "48px", padding: "0 22px", borderRadius: "12px", background: "#FFFFFF", border: "1px solid rgba(27,26,20,.12)", color: "#1B1A14", font: "var(--weight-medium) 16px/1 var(--font-core)", textDecoration: "none" }} className={"tklandingh8"}>
                Sign in
              </a>
            </div>
            <p data-reveal="" style={{ margin: "12px 0 0", font: "var(--type-meta)", color: "#8A8672" }}>
              Free plan for small teams · Two-step sign-in · Export your data any time
            </p>
          </div>
        </div>
        <div style={{ position: "relative", maxWidth: "1180px", margin: "40px auto 0" }}>
          <div style={{ position: "relative", borderRadius: "16px", overflow: "hidden", background: "#FFFFFF", border: "1px solid rgba(0,0,0,.05)", boxShadow: "0 40px 80px -30px rgba(27,26,20,.22), 0 10px 30px -12px rgba(27,26,20,.08)" }}>
            <div style={{ display: "flex", alignItems: "center", gap: "6px", padding: "10px 14px", borderBottom: "1px solid rgba(0,0,0,.05)" }}>
              <span style={{ width: "10px", height: "10px", borderRadius: "50%", background: "#F2AE9F" }} />
              <span style={{ width: "10px", height: "10px", borderRadius: "50%", background: "#FBE77C" }} />
              <span style={{ width: "10px", height: "10px", borderRadius: "50%", background: "#BEDC8C" }} />
              <span style={{ flex: "1", margin: "0 60px", height: "22px", borderRadius: "6px", background: "#F5F4E9", font: "var(--type-meta)", color: "#8A8672", display: "flex", alignItems: "center", justifyContent: "center" }}>
                taskeni.app
              </span>
            </div>
            <div data-you-area="" onMouseMove={v.onYouMove} onMouseLeave={v.onYouLeave} style={{ position: "relative", aspectRatio: "1120 / 660", overflow: "hidden", background: "#F5F4E9", cursor: v.you?.cursor }}>
              {(v.heroShots || []).map((s, i0) => (
                <Fragment key={s != null && typeof s === 'object' && (s.id ?? s.key) != null ? String(s.id ?? s.key) + ':' + i0 : i0}>
                  <div role="img" aria-label={s.alt} style={{ position: "absolute", inset: "0", pointerEvents: "none", opacity: s.opacity, transform: `scale(${s.scale ?? ''})`, transition: "opacity 600ms var(--ease-standard), transform 900ms var(--ease-standard)" }}>
                    <AppMock view={s.view} />
                  </div>
                </Fragment>
              ))}
              <div data-cursor="a" style={{ position: "absolute", left: "0", top: "0", pointerEvents: "none", display: "flex", alignItems: "flex-start", gap: "2px" }}>
                <DS.Icon name="arrow-up-right" size={18} color="#C68577" style={{ transform: "rotate(-90deg)" }} />
                <span style={{ marginTop: "14px", padding: "4px 8px", borderRadius: "7px", background: "#F2AE9F", font: "var(--weight-medium) 12px/1 var(--font-core)", color: "#1B1A14", whiteSpace: "nowrap" }}>
                  Priya
                </span>
              </div>
              <div data-cursor="b" style={{ position: "absolute", left: "0", top: "0", pointerEvents: "none", display: "flex", alignItems: "flex-start", gap: "2px" }}>
                <DS.Icon name="arrow-up-right" size={18} color="#468A91" style={{ transform: "rotate(-90deg)" }} />
                <span style={{ marginTop: "14px", padding: "4px 8px", borderRadius: "7px", background: "#AED8DC", font: "var(--weight-medium) 12px/1 var(--font-core)", color: "#1B1A14", whiteSpace: "nowrap" }}>
                  Marco
                </span>
              </div>
              <div aria-hidden="true" style={{ position: "absolute", left: "0", top: "0", zIndex: "3", pointerEvents: "none", display: v.you?.display, alignItems: "flex-start", gap: "2px", transform: `translate(${v.you?.x ?? ''}, ${v.you?.y ?? ''})` }}>
                <DS.Icon name="arrow-up-right" size={18} color="#1B1A14" style={{ transform: "rotate(-90deg)" }} />
                <span style={{ marginTop: "14px", padding: "4px 8px", borderRadius: "7px", background: "#1B1A14", font: "var(--weight-medium) 12px/1 var(--font-core)", color: "#FFFFFF", whiteSpace: "nowrap" }}>
                  You
                </span>
              </div>
            </div>
          </div>
          <div data-float="1" style={{ position: "absolute", left: "max(-46px, calc(12px - (100vw - min(1040px, 100vw - 48px)) / 2))", top: "38%", width: "230px", padding: "12px", borderRadius: "14px", background: "#FFFFFF", border: "1px solid rgba(27,26,20,.08)", boxShadow: "0 20px 40px -18px rgba(27,26,20,.3)", textAlign: "left" }}>
            <div style={{ display: "flex", gap: "6px", marginBottom: "8px" }}>
              <span style={{ padding: "2px 7px", borderRadius: "6px", background: "#AED8DC", font: "var(--weight-medium) 11px/1.4 var(--font-core)" }}>
                Design
              </span>
              <span style={{ padding: "2px 7px", borderRadius: "6px", background: "#FBE77C", font: "var(--weight-medium) 11px/1.4 var(--font-core)" }}>
                Tomorrow
              </span>
            </div>
            <div style={{ font: "var(--weight-medium) 14px/1.35 var(--font-core)" }}>
              Homepage hero, round two
            </div>
            <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", marginTop: "10px" }}>
              <span style={{ font: "12px/1 var(--font-mono)", color: "#8A8672" }}>
                TSK-281
              </span>
              <span style={{ display: "flex", alignItems: "center", gap: "5px", font: "var(--type-meta)", color: "#5B5847" }}>
                <DS.Icon name="circle-check" size={13} color="#92A96B" />
                3/4
              </span>
            </div>
          </div>
          <div data-float="2" style={{ position: "absolute", right: "max(-40px, calc(12px - (100vw - min(1040px, 100vw - 48px)) / 2))", top: "16%", width: "200px", padding: "14px", borderRadius: "14px", background: "#1B1A14", color: "#F5F4E9", boxShadow: "0 20px 40px -18px rgba(27,26,20,.45)", textAlign: "left" }}>
            <div style={{ display: "flex", alignItems: "center", gap: "6px", font: "var(--type-label-sm)", color: "#CFCAB3" }}>
              <DS.Icon name="clock" size={13} color="#FBE77C" />
              Timer running
            </div>
            <div style={{ font: "300 30px/1.1 var(--font-display)", letterSpacing: "-0.02em", marginTop: "6px", fontVariantNumeric: "tabular-nums" }}>
              {v.timer}
            </div>
            <div style={{ font: "var(--type-meta)", color: "#CFCAB3", marginTop: "4px" }}>
              Onboarding checklist copy
            </div>
          </div>
          <div data-toast="" style={{ position: "absolute", right: "24px", bottom: "-22px", display: "flex", alignItems: "center", gap: "10px", padding: "10px 14px", borderRadius: "12px", background: "#FFFFFF", border: "1px solid rgba(27,26,20,.08)", boxShadow: "0 16px 34px -16px rgba(27,26,20,.35)", textAlign: "left" }}>
            <span style={{ display: "inline-flex", alignItems: "center", justifyContent: "center", width: "26px", height: "26px", borderRadius: "50%", background: v.toast?.bg, font: "var(--weight-medium) 11px/1 var(--font-core)" }}>
              {v.toast?.initials}
            </span>
            <span style={{ font: "var(--type-body-sm)", color: "#1B1A14" }}>
              <strong style={{ fontWeight: "500" }}>
                {v.toast?.who}
              </strong>
              {" "}{v.toast?.text}
            </span>
          </div>
        </div>
      </header>
      <div>
        <section id="how" aria-labelledby="how-h" style={{ maxWidth: "1180px", margin: "0 auto", padding: "96px 24px 0" }}>
          <div data-reveal="" style={{ textAlign: "center" }}>
            <div style={{ font: "var(--type-eyebrow)", letterSpacing: "var(--tracking-caps)", textTransform: "uppercase", color: "#7A6400" }}>
              How it works
            </div>
            <h2 id="how-h" style={{ margin: "12px 0 0", font: "300 clamp(34px, 4.6vw, 54px)/1.06 var(--font-display)", letterSpacing: "-0.03em", textWrap: "balance", marginLeft: "auto", marginRight: "auto", maxWidth: "20ch" }}>
              Up and running in three steps.
            </h2>
          </div>
          <ol style={{ listStyle: "none", margin: "40px 0 0", padding: "0", display: "grid", gridTemplateColumns: "repeat(auto-fit, minmax(260px, 1fr))", gap: "14px" }}>
            <li data-reveal="" data-d="0" style={{ position: "relative", padding: "26px", borderRadius: "20px", background: "#FFFFFF", border: "1px solid rgba(0,0,0,.05)" }}>
              <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between" }}>
                <span style={{ display: "inline-flex", alignItems: "center", justifyContent: "center", width: "40px", height: "40px", borderRadius: "12px", background: "#FBE77C" }}>
                  <DS.Icon name="columns-3" size={16} color="#1B1A14" />
                </span>
                <span style={{ font: "300 40px/1 var(--font-display)", color: "#CFCAB3" }}>
                  01
                </span>
              </div>
              <h3 style={{ margin: "18px 0 0", font: "400 22px/1.2 var(--font-display)", letterSpacing: "-0.02em" }}>
                Create a board
              </h3>
              <p style={{ margin: "8px 0 0", font: "var(--type-body-sm)", color: "#5B5847", textWrap: "pretty" }}>
                Pick a template for launches, sprints, or content, or start blank. Lists, labels, and a completion list are ready in a minute.
              </p>
            </li>
            <li data-reveal="" data-d="90" style={{ position: "relative", padding: "26px", borderRadius: "20px", background: "#FFFFFF", border: "1px solid rgba(0,0,0,.05)" }}>
              <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between" }}>
                <span style={{ display: "inline-flex", alignItems: "center", justifyContent: "center", width: "40px", height: "40px", borderRadius: "12px", background: "#AED8DC" }}>
                  <DS.Icon name="users" size={16} color="#1B1A14" />
                </span>
                <span style={{ font: "300 40px/1 var(--font-display)", color: "#CFCAB3" }}>
                  02
                </span>
              </div>
              <h3 style={{ margin: "18px 0 0", font: "400 22px/1.2 var(--font-display)", letterSpacing: "-0.02em" }}>
                Add your team
              </h3>
              <p style={{ margin: "8px 0 0", font: "var(--type-body-sm)", color: "#5B5847", textWrap: "pretty" }}>
                Invite by email. Teammates join the workspace; clients and freelancers join one board as guests.
              </p>
            </li>
            <li data-reveal="" data-d="180" style={{ position: "relative", padding: "26px", borderRadius: "20px", background: "#FFFFFF", border: "1px solid rgba(0,0,0,.05)" }}>
              <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between" }}>
                <span style={{ display: "inline-flex", alignItems: "center", justifyContent: "center", width: "40px", height: "40px", borderRadius: "12px", background: "#BEDC8C" }}>
                  <DS.Icon name="calendar-days" size={16} color="#1B1A14" />
                </span>
                <span style={{ font: "300 40px/1 var(--font-display)", color: "#CFCAB3" }}>
                  03
                </span>
              </div>
              <h3 style={{ margin: "18px 0 0", font: "400 22px/1.2 var(--font-display)", letterSpacing: "-0.02em" }}>
                Work from one plan
              </h3>
              <p style={{ margin: "8px 0 0", font: "var(--type-body-sm)", color: "#5B5847", textWrap: "pretty" }}>
                Everyone sees the same tasks as a board, a list, a table, or a timeline. Reminders and recurring tasks keep it moving.
              </p>
            </li>
          </ol>
        </section>
        <div aria-hidden="true" style={{ maxWidth: "1180px", margin: "110px auto 0", padding: "0 24px", display: "flex", alignItems: "center", gap: "18px" }}>
          <span style={{ flex: "1", height: "1px", background: "rgba(27,26,20,.12)" }} />
          <img src="/brand/taskeni-mark.svg" alt="" style={{ width: "22px", height: "22px", display: "block", opacity: ".9" }} />
          <span style={{ flex: "1", height: "1px", background: "rgba(27,26,20,.12)" }} />
        </div>
        <section id="views" style={{ maxWidth: "1180px", margin: "0 auto", padding: "64px 24px 0" }}>
          <div data-reveal="" style={{ display: "flex", alignItems: "flex-end", justifyContent: "space-between", gap: "24px", flexWrap: "wrap" }}>
            <div style={{ maxWidth: "620px" }} />
          </div>
          <div style={{ display: "flex", flexWrap: "wrap", gap: "28px", marginTop: "44px", alignItems: "stretch" }}>
            <div style={{ flex: "1 1 280px", maxWidth: "360px", alignSelf: "flex-start", position: "sticky", top: "96px", display: "flex", flexDirection: "column", gap: "8px" }}>
              <h2 style={{ margin: "0 0 20px", font: "300 clamp(34px, 4.6vw, 54px)/1.06 var(--font-display)", letterSpacing: "-0.03em", textWrap: "balance" }}>
                Four views of the same plan. Pick the one that fits the job.
              </h2>
              {(v.views || []).map((v, i0) => (
                <Fragment key={v != null && typeof v === 'object' && (v.id ?? v.key) != null ? String(v.id ?? v.key) + ':' + i0 : i0}>
                  <button type="button" onClick={v.onClick} style={{ position: "relative", display: "flex", flexDirection: "column", gap: "6px", padding: "16px 18px", borderRadius: "14px", border: `1px solid ${v.border ?? ''}`, background: v.bg, cursor: "pointer", textAlign: "left", overflow: "hidden", transition: "background 200ms var(--ease-standard)" }}>
                    <span style={{ display: "flex", alignItems: "center", gap: "10px", font: "var(--weight-medium) 16px/1.2 var(--font-core)", color: "#1B1A14" }}>
                      <span style={{ display: "inline-flex", alignItems: "center", justifyContent: "center", width: "30px", height: "30px", borderRadius: "9px", background: v.chip }}>
                        <DS.Icon name={v.icon} size={15} color="#1B1A14" />
                      </span>
                      {" "}{v.label}{" "}
                    </span>
                    <span style={{ display: v.descDisplay, font: "var(--type-body-sm)", color: "#5B5847", textWrap: "pretty", paddingLeft: "40px" }}>
                      {v.desc}
                    </span>
                    <span style={{ position: "absolute", left: "0", bottom: "0", height: "3px", width: v.progress, background: "#1B1A14" }} />
                  </button>
                </Fragment>
              ))}
            </div>
            <div data-reveal="" style={{ flex: "2 1 480px", minWidth: "0", minHeight: "560px", display: "flex", flexDirection: "column", position: "relative", borderRadius: "16px", overflow: "hidden", background: "#FFFFFF", border: "1px solid rgba(0,0,0,.05)", boxShadow: "0 30px 60px -30px rgba(27,26,20,.22)" }}>
              <div style={{ display: "flex", alignItems: "center", gap: "10px", height: "38px", padding: "0 12px", background: "#FFFFFF", borderBottom: "1px solid rgba(0,0,0,.05)" }}>
                <span style={{ display: "flex", gap: "6px" }}>
                  <span style={{ width: "10px", height: "10px", borderRadius: "50%", background: "#F2AE9F" }} />
                  <span style={{ width: "10px", height: "10px", borderRadius: "50%", background: "#FBE77C" }} />
                  <span style={{ width: "10px", height: "10px", borderRadius: "50%", background: "#BEDC8C" }} />
                </span>
                <span style={{ display: "inline-flex", alignItems: "center", gap: "7px", height: "28px", padding: "0 12px", marginTop: "10px", borderRadius: "8px 8px 0 0", background: "#F5F4E9", font: "var(--weight-medium) 12px/1 var(--font-core)" }}>
                  <img src="/brand/taskeni-mark.svg" alt="" style={{ width: "14px", height: "14px" }} />
                  Taskeni
                </span>
                <span style={{ flex: "1", maxWidth: "420px", margin: "0 auto", height: "24px", borderRadius: "7px", background: "#F5F4E9", display: "flex", alignItems: "center", justifyContent: "center", gap: "6px", font: "var(--type-meta)", color: "#5B5847" }}>
                  <DS.Icon name="lock" size={11} color="#8A8672" />
                  taskeni.app
                </span>
                <span style={{ width: "90px" }} />
              </div>
              <div style={{ position: "relative", flex: "1", minHeight: "540px", overflow: "hidden", background: "#F5F4E9" }}>
                {(v.viewShots || []).map((s, i0) => (
                  <Fragment key={s != null && typeof s === 'object' && (s.id ?? s.key) != null ? String(s.id ?? s.key) + ':' + i0 : i0}>
                    <div role="img" aria-label={s.alt} style={{ position: "absolute", inset: "0", pointerEvents: "none", opacity: s.opacity, transform: `translateY(${s.y ?? ''})`, transition: "opacity 500ms var(--ease-standard), transform 700ms var(--ease-standard)" }}>
                      <AppMock view={s.view} fill={true} style={{ display: "block", width: "100%", height: "100%" }} />
                    </div>
                  </Fragment>
                ))}
              </div>
            </div>
          </div>
        </section>
        <div aria-hidden="true" style={{ maxWidth: "1180px", margin: "110px auto 0", padding: "0 24px", display: "flex", alignItems: "center", gap: "18px" }}>
          <span style={{ flex: "1", height: "1px", background: "rgba(27,26,20,.12)" }} />
          <img src="/brand/taskeni-mark.svg" alt="" style={{ width: "22px", height: "22px", display: "block", opacity: ".9" }} />
          <span style={{ flex: "1", height: "1px", background: "rgba(27,26,20,.12)" }} />
        </div>
        <section id="features" style={{ maxWidth: "1180px", margin: "0 auto", padding: "64px 24px 0" }}>
          <div data-reveal="" style={{ maxWidth: "720px" }}>
            <h2 style={{ margin: "0", font: "300 clamp(34px, 4.6vw, 54px)/1.06 var(--font-display)", letterSpacing: "-0.03em", textWrap: "balance" }}>
              The tools a working day needs, built in rather than bolted on.
            </h2>
          </div>
          <div style={{ display: "grid", gridTemplateColumns: "repeat(6, minmax(0, 1fr))", gap: "16px", marginTop: "44px" }}>
            <div data-reveal="" style={{ gridColumn: "span 4", minWidth: "0", position: "relative", padding: "28px", borderRadius: "24px", background: "#FBE77C", overflow: "hidden", minHeight: "360px", display: "flex", flexDirection: "column" }}>
              <div style={{ position: "relative", zIndex: "1", maxWidth: "420px" }}>
                <div style={{ font: "400 26px/1.15 var(--font-display)", letterSpacing: "-0.02em" }}>
                  Your whole day, at a glance
                </div>
                <p style={{ margin: "10px 0 0", font: "var(--type-body-sm)", color: "#3E3B2E", textWrap: "pretty" }}>
                  Home shows what's overdue, what's due this week, and how every board is moving, before your first coffee.
                </p>
              </div>
              <div role="img" aria-label="Taskeni Home screen" data-parallax="" style={{ position: "relative", margin: "24px -44px -70px 0", borderRadius: "14px", border: "6px solid #FFFFFF", boxShadow: "0 30px 60px -24px rgba(27,26,20,.45)", overflow: "hidden", background: "#F5F4E9" }}>
                <AppMock view="home" />
              </div>
            </div>
            <div data-reveal="" style={{ gridColumn: "span 2", minWidth: "0", padding: "26px", borderRadius: "24px", background: "#1B1A14", color: "#F5F4E9", display: "flex", flexDirection: "column", minHeight: "360px" }}>
              <div style={{ font: "400 24px/1.15 var(--font-display)", letterSpacing: "-0.02em" }}>
                Search anything
              </div>
              <p style={{ margin: "10px 0 0", font: "var(--type-body-sm)", color: "#CFCAB3", textWrap: "pretty" }}>
                Boards, tasks, and task keys from any screen. Try it: press the keys.
              </p>
              <div style={{ marginTop: "18px", borderRadius: "14px", background: "#FFFFFF", color: "#1B1A14", boxShadow: "0 20px 40px -18px rgba(0,0,0,.6)", overflow: "hidden" }}>
                <div style={{ display: "flex", alignItems: "center", gap: "8px", height: "42px", padding: "0 12px", borderBottom: "1px solid rgba(27,26,20,.08)" }}>
                  <DS.Icon name="search" size={15} color="#8A8672" />
                  <span style={{ flex: "1", font: "var(--type-body-sm)", color: v.search?.qColor }}>
                    {v.search?.query}
                  </span>
                  <span style={{ padding: "2px 6px", borderRadius: "5px", background: "#F5F4E9", font: "var(--weight-medium) 11px/1.4 var(--font-core)", color: "#8A8672" }}>
                    esc
                  </span>
                </div>
                <div style={{ padding: "6px" }}>
                  {(v.search?.groups || []).map((g, i0) => (
                    <Fragment key={g != null && typeof g === 'object' && (g.id ?? g.key) != null ? String(g.id ?? g.key) + ':' + i0 : i0}>
                      <div style={{ padding: "6px 8px 4px", font: "var(--type-eyebrow)", letterSpacing: "var(--tracking-caps)", textTransform: "uppercase", color: "#8A8672" }}>
                        {g.title}
                      </div>
                      {(g.items || []).map((r, i1) => (
                        <Fragment key={r != null && typeof r === 'object' && (r.id ?? r.key) != null ? String(r.id ?? r.key) + ':' + i1 : i1}>
                          <div style={{ display: "flex", alignItems: "center", gap: "9px", padding: "7px 8px", borderRadius: "8px", background: r.bg }}>
                            <DS.Icon name={r.icon} size={14} color="#5B5847" />
                            <span style={{ flex: "1", minWidth: "0", font: "var(--type-body-sm)", whiteSpace: "nowrap", overflow: "hidden", textOverflow: "ellipsis" }}>
                              {r.title}
                            </span>
                            <span style={{ font: "11px/1 var(--font-mono)", color: "#8A8672" }}>
                              {r.meta}
                            </span>
                          </div>
                        </Fragment>
                      ))}
                    </Fragment>
                  ))}
                </div>
              </div>
              <div style={{ flex: "1" }} />
              <div style={{ display: "flex", gap: "10px", justifyContent: "center", margin: "22px 0 16px" }}>
                {(v.keycaps || []).map((k, i0) => (
                  <Fragment key={k != null && typeof k === 'object' && (k.id ?? k.key) != null ? String(k.id ?? k.key) + ':' + i0 : i0}>
                    <button type="button" onClick={k.onClick} style={{ display: "inline-flex", alignItems: "center", justifyContent: "center", width: "70px", height: "70px", borderRadius: "16px", border: "1px solid #3A382F", background: k.bg, color: k.color, boxShadow: k.shadow, font: "400 28px/1 var(--font-display)", cursor: "pointer", transform: `translateY(${k.y ?? ''})`, transition: "transform 90ms, background 120ms, box-shadow 90ms" }}>
                      {k.label}
                    </button>
                  </Fragment>
                ))}
              </div>
            </div>
            <div data-reveal="" style={{ gridColumn: "span 2", minWidth: "0", padding: "26px", borderRadius: "24px", background: "#FFFFFF", border: "1px solid rgba(27,26,20,.08)", display: "flex", flexDirection: "column", gap: "14px" }}>
              <div style={{ display: "flex", alignItems: "center", gap: "12px" }}>
                <svg width="48" height="48" viewBox="0 0 48 48" style={{ flex: "0 0 auto" }}>
                  <circle cx="24" cy="24" r="20" fill="none" stroke="#ECEAD9" strokeWidth="4" />
                  <circle cx="24" cy="24" r="20" fill="none" stroke="#92A96B" strokeWidth="4" strokeLinecap="round" strokeDasharray="125.66" strokeDashoffset={v.otp?.offset} transform="rotate(-90 24 24)" style={{ transition: "stroke-dashoffset 1s linear" }} />
                </svg>
                <div style={{ font: "300 34px/1 var(--font-display)", letterSpacing: "0.08em", fontVariantNumeric: "tabular-nums" }}>
                  {v.otp?.code}
                </div>
              </div>
              <div style={{ font: "400 22px/1.15 var(--font-display)", letterSpacing: "-0.02em" }}>
                Two-step sign-in
              </div>
              <p style={{ margin: "0", font: "var(--type-body-sm)", color: "#5B5847", textWrap: "pretty" }}>
                Works with any authenticator app, with ten backup codes for the day you lose your phone.
              </p>
            </div>
            <div data-reveal="" style={{ gridColumn: "span 2", minWidth: "0", padding: "26px", borderRadius: "24px", background: "#AED8DC", display: "flex", flexDirection: "column", gap: "14px" }}>
              <div style={{ display: "flex", flexWrap: "wrap", gap: "6px" }}>
                {(v.cadences || []).map((cd, i0) => (
                  <Fragment key={cd != null && typeof cd === 'object' && (cd.id ?? cd.key) != null ? String(cd.id ?? cd.key) + ':' + i0 : i0}>
                    <span style={{ display: "inline-flex", alignItems: "center", gap: "6px", height: "30px", padding: "0 11px", borderRadius: "999px", background: cd.bg, font: "var(--weight-medium) 13px/1 var(--font-core)", transition: "background 300ms" }}>
                      <DS.Icon name="repeat" size={13} color="#1B1A14" />
                      {cd.label}
                    </span>
                  </Fragment>
                ))}
              </div>
              <div style={{ font: "400 22px/1.15 var(--font-display)", letterSpacing: "-0.02em" }}>
                Recurring work, handled
              </div>
              <p style={{ margin: "0", font: "var(--type-body-sm)", color: "#1E3B3E", textWrap: "pretty" }}>
                Weekly reports, monthly invoices, and the Tuesday standup notes show up on their own, on time.
              </p>
            </div>
            <div data-reveal="" style={{ gridColumn: "span 2", minWidth: "0", padding: "26px", borderRadius: "24px", background: "#FFFFFF", border: "1px solid rgba(27,26,20,.08)", display: "flex", flexDirection: "column", gap: "14px" }}>
              <div style={{ display: "flex", gap: "8px", flexWrap: "wrap" }}>
                {(v.reactions || []).map((rx, i0) => (
                  <Fragment key={rx != null && typeof rx === 'object' && (rx.id ?? rx.key) != null ? String(rx.id ?? rx.key) + ':' + i0 : i0}>
                    <button type="button" onClick={rx.onClick} style={{ display: "inline-flex", alignItems: "center", gap: "6px", height: "34px", padding: "0 12px", borderRadius: "999px", border: `1px solid ${rx.border ?? ''}`, background: rx.bg, cursor: "pointer", font: "var(--weight-medium) 13px/1 var(--font-core)", color: "#1B1A14", transform: `scale(${rx.scale ?? ''})`, transition: "transform 180ms var(--ease-standard), background 160ms" }}>
                      <DS.Icon name={rx.icon} size={14} color="#1B1A14" />
                      {rx.label}{" "}
                      <span style={{ fontVariantNumeric: "tabular-nums", color: "#5B5847" }}>
                        {rx.count}
                      </span>
                    </button>
                  </Fragment>
                ))}
              </div>
              <div style={{ font: "400 22px/1.15 var(--font-display)", letterSpacing: "-0.02em" }}>
                Talk where the work is
              </div>
              <p style={{ margin: "0", font: "var(--type-body-sm)", color: "#5B5847", textWrap: "pretty" }}>
                Comments, @mentions, and quick reactions sit on the task itself, so nobody digs through chat for the decision.
              </p>
            </div>
            <div data-reveal="" style={{ gridColumn: "span 3", minWidth: "0", position: "relative", padding: "26px", borderRadius: "24px", background: "#BEDC8C", overflow: "hidden", minHeight: "320px", display: "flex", flexDirection: "column" }}>
              <div style={{ maxWidth: "420px", position: "relative", zIndex: "1" }}>
                <div style={{ font: "400 24px/1.15 var(--font-display)", letterSpacing: "-0.02em" }}>
                  Subtasks, blockers, and time
                </div>
                <p style={{ margin: "10px 0 0", font: "var(--type-body-sm)", color: "#2E3A1C", textWrap: "pretty" }}>
                  Break work down, mark what's waiting on what, and log hours against an estimate.
                </p>
              </div>
              <div role="img" aria-label="Task detail with properties" data-parallax="" style={{ position: "relative", margin: "24px -44px -70px 0", borderRadius: "14px", border: "6px solid #FFFFFF", boxShadow: "0 30px 60px -24px rgba(27,26,20,.45)", overflow: "hidden", background: "#F5F4E9" }}>
                <AppMock view="task" chrome={false} />
              </div>
            </div>
            <div data-reveal="" style={{ gridColumn: "span 3", minWidth: "0", position: "relative", padding: "26px", borderRadius: "24px", background: "#F2AE9F", overflow: "hidden", minHeight: "320px", display: "flex", flexDirection: "column" }}>
              <div style={{ maxWidth: "420px", position: "relative", zIndex: "1" }}>
                <div style={{ font: "400 24px/1.15 var(--font-display)", letterSpacing: "-0.02em" }}>
                  See who did what
                </div>
                <p style={{ margin: "10px 0 0", font: "var(--type-body-sm)", color: "#4A2A22", textWrap: "pretty" }}>
                  Team activity lists every move, edit, and comment by day, filtered by person or board.
                </p>
              </div>
              <div role="img" aria-label="Team activity page" data-parallax="" style={{ position: "relative", margin: "24px -44px -70px 0", borderRadius: "14px", border: "6px solid #FFFFFF", boxShadow: "0 30px 60px -24px rgba(27,26,20,.45)", overflow: "hidden", background: "#F5F4E9" }}>
                <AppMock view="activity" chrome={false} />
              </div>
            </div>
          </div>
        </section>
        <section aria-label="Taskeni in numbers" style={{ maxWidth: "1180px", margin: "24px auto 0", padding: "0 24px" }}>
          <div data-reveal="" style={{ display: "grid", gridTemplateColumns: "repeat(auto-fit, minmax(200px, 1fr))", gap: "12px", padding: "8px", borderRadius: "22px", background: "#1B1A14" }}>
            {(v.stats || []).map((st, i0) => (
              <Fragment key={st != null && typeof st === 'object' && (st.id ?? st.key) != null ? String(st.id ?? st.key) + ':' + i0 : i0}>
                <div style={{ padding: "22px 24px", borderRadius: "16px", background: "#2A2921", color: "#F5F4E9" }}>
                  <div style={{ display: "flex", alignItems: "baseline", gap: "6px" }}>
                    <span style={{ font: "300 44px/1 var(--font-display)", letterSpacing: "-0.03em", fontVariantNumeric: "tabular-nums" }}>
                      {st.value}
                    </span>
                    <span style={{ font: "var(--type-label)", color: "#FBE77C" }}>
                      {st.unit}
                    </span>
                  </div>
                  <div style={{ marginTop: "8px", font: "var(--type-body-sm)", color: "#CFCAB3", textWrap: "pretty" }}>
                    {st.label}
                  </div>
                </div>
              </Fragment>
            ))}
          </div>
        </section>
        <div aria-hidden="true" style={{ maxWidth: "1180px", margin: "110px auto 0", padding: "0 24px", display: "flex", alignItems: "center", gap: "18px" }}>
          <span style={{ flex: "1", height: "1px", background: "rgba(27,26,20,.12)" }} />
          <img src="/brand/taskeni-mark.svg" alt="" style={{ width: "22px", height: "22px", display: "block", opacity: ".9" }} />
          <span style={{ flex: "1", height: "1px", background: "rgba(27,26,20,.12)" }} />
        </div>
        <section id="use-cases" aria-labelledby="uc-h" style={{ maxWidth: "1180px", margin: "0 auto", padding: "64px 24px 0" }}>
          <div data-reveal="" style={{ display: "flex", alignItems: "flex-end", justifyContent: "space-between", gap: "24px", flexWrap: "wrap" }}>
            <div style={{ maxWidth: "640px" }}>
              <div style={{ font: "var(--type-eyebrow)", letterSpacing: "var(--tracking-caps)", textTransform: "uppercase", color: "#7A6400" }}>
                Use cases
              </div>
              <h2 id="uc-h" style={{ margin: "12px 0 0", font: "300 clamp(34px, 4.6vw, 54px)/1.06 var(--font-display)", letterSpacing: "-0.03em", textWrap: "balance" }}>
                Three teams, three ways to run a board.
              </h2>
            </div>
            <div role="tablist" aria-label="Use cases" style={{ display: "inline-flex", gap: "4px", padding: "4px", borderRadius: "12px", background: "#ECEAD9" }}>
              {(v.ucTabs || []).map((t, i0) => (
                <Fragment key={t != null && typeof t === 'object' && (t.id ?? t.key) != null ? String(t.id ?? t.key) + ':' + i0 : i0}>
                  <button type="button" role="tab" aria-selected={t.on} onClick={t.onClick} style={{ height: "36px", padding: "0 16px", border: "none", borderRadius: "9px", background: t.bg, boxShadow: t.shadow, cursor: "pointer", font: "var(--weight-medium) 14px/1 var(--font-core)", color: "#1B1A14" }}>
                    {t.label}
                  </button>
                </Fragment>
              ))}
            </div>
          </div>
          <div data-reveal="" style={{ display: "flex", flexWrap: "wrap", marginTop: "36px", borderRadius: "28px", overflow: "hidden", background: "#FFFFFF", border: "1px solid rgba(27,26,20,.08)" }}>
            <div style={{ flex: "1 1 360px", minWidth: "0", padding: "36px", display: "flex", flexDirection: "column", gap: "22px" }}>
              <div style={{ display: "flex", alignItems: "center", gap: "12px" }}>
                <span style={{ display: "inline-flex", alignItems: "center", justifyContent: "center", width: "44px", height: "44px", borderRadius: "12px", background: v.uc?.bg }}>
                  <DS.Icon name={v.uc?.icon} size={20} color="#1B1A14" />
                </span>
                <div>
                  <div style={{ font: "400 26px/1.1 var(--font-display)", letterSpacing: "-0.02em" }}>
                    {v.uc?.title}
                  </div>
                  <div style={{ font: "var(--type-meta)", color: "#8A8672", marginTop: "3px" }}>
                    {v.uc?.team}
                  </div>
                </div>
              </div>
              <div>
                <h3 style={{ margin: "0", font: "var(--weight-medium) 13px/1 var(--font-core)", letterSpacing: ".04em", textTransform: "uppercase", color: "#8A8672" }}>
                  The challenge
                </h3>
                <p style={{ margin: "8px 0 0", font: "var(--type-body)", color: "#3E3B2E", textWrap: "pretty" }}>
                  {v.uc?.challenge}
                </p>
              </div>
              <div>
                <h3 style={{ margin: "0", font: "var(--weight-medium) 13px/1 var(--font-core)", letterSpacing: ".04em", textTransform: "uppercase", color: "#8A8672" }}>
                  The workflow
                </h3>
                <ol style={{ listStyle: "none", margin: "12px 0 0", padding: "0", display: "flex", flexDirection: "column", gap: "10px" }}>
                  {(v.uc?.steps || []).map((st, i0) => (
                    <Fragment key={st != null && typeof st === 'object' && (st.id ?? st.key) != null ? String(st.id ?? st.key) + ':' + i0 : i0}>
                      <li style={{ display: "flex", gap: "12px", alignItems: "flex-start" }}>
                        <span style={{ flex: "0 0 auto", display: "inline-flex", alignItems: "center", justifyContent: "center", width: "26px", height: "26px", borderRadius: "8px", background: v.uc?.bg, font: "var(--weight-medium) 13px/1 var(--font-core)" }}>
                          {st.n}
                        </span>
                        <span style={{ font: "var(--type-body-sm)", color: "#3E3B2E", textWrap: "pretty" }}>
                          <strong style={{ fontWeight: "500", color: "#1B1A14" }}>
                            {st.title}.
                          </strong>
                          {" "}{st.body}
                        </span>
                      </li>
                    </Fragment>
                  ))}
                </ol>
              </div>
              <div style={{ display: "flex", flexWrap: "wrap", gap: "6px", marginTop: "auto" }}>
                {(v.uc?.tags || []).map((tg, i0) => (
                  <Fragment key={tg != null && typeof tg === 'object' && (tg.id ?? tg.key) != null ? String(tg.id ?? tg.key) + ':' + i0 : i0}>
                    <span style={{ display: "inline-flex", alignItems: "center", gap: "6px", padding: "5px 10px", borderRadius: "8px", background: "#F5F4E9", font: "var(--weight-medium) 12px/1.3 var(--font-core)", color: "#3E3B2E" }}>
                      <DS.Icon name="check" size={12} color="#5E7A2E" />
                      {tg}
                    </span>
                  </Fragment>
                ))}
              </div>
            </div>
            <div style={{ flex: "1.3 1 460px", minWidth: "0", minHeight: "520px", display: "flex", padding: "28px 0 0 28px", background: v.uc?.bg, transition: "background 400ms var(--ease-standard)" }}>
              <div style={{ position: "relative", flex: "1", minWidth: "0", borderRadius: "14px 0 0 0", overflow: "hidden", border: "6px solid #FFFFFF", borderRight: "none", borderBottom: "none", boxShadow: "0 30px 60px -30px rgba(27,26,20,.4)" }}>
                {(v.ucViews || []).map((uv, i0) => (
                  <Fragment key={uv != null && typeof uv === 'object' && (uv.id ?? uv.key) != null ? String(uv.id ?? uv.key) + ':' + i0 : i0}>
                    <div role="img" aria-label={uv.alt} style={{ display: uv.display, position: "absolute", inset: "0" }}>
                      <AppMock view={uv.view} fill={true} style={{ display: "block", width: "100%", height: "100%" }} />
                    </div>
                  </Fragment>
                ))}
              </div>
            </div>
          </div>
        </section>
        <div aria-hidden="true" style={{ maxWidth: "1180px", margin: "110px auto 0", padding: "0 24px", display: "flex", alignItems: "center", gap: "18px" }}>
          <span style={{ flex: "1", height: "1px", background: "rgba(27,26,20,.12)" }} />
          <img src="/brand/taskeni-mark.svg" alt="" style={{ width: "22px", height: "22px", display: "block", opacity: ".9" }} />
          <span style={{ flex: "1", height: "1px", background: "rgba(27,26,20,.12)" }} />
        </div>
        <section id="try" style={{ maxWidth: "1180px", margin: "0 auto", padding: "64px 24px 0" }}>
          <div data-reveal="" style={{ textAlign: "center", maxWidth: "700px", margin: "0 auto" }}>
            <h2 style={{ margin: "0", font: "300 clamp(34px, 4.6vw, 54px)/1.06 var(--font-display)", letterSpacing: "-0.03em", textWrap: "balance" }}>
              Try it before you sign up.
            </h2>
            <p style={{ margin: "14px auto 0", font: "var(--type-body)", color: "#5B5847" }}>
              This board is real. Drag a card to another list, tick one off, or add your own, and watch the progress bar follow.
            </p>
          </div>
          <div data-demo="" style={{ position: "relative", marginTop: "40px", padding: "18px", borderRadius: "24px", background: "#FFFFFF", border: "1px solid rgba(27,26,20,.08)", boxShadow: "0 30px 60px -32px rgba(27,26,20,.3)" }}>
            <div style={{ display: "flex", alignItems: "center", gap: "12px", flexWrap: "wrap", padding: "4px 6px 16px" }}>
              <span style={{ display: "inline-flex", alignItems: "center", justifyContent: "center", width: "32px", height: "32px", borderRadius: "10px", background: "#FBE77C" }}>
                <DS.Icon name="columns-3" size={16} color="#1B1A14" />
              </span>
              <span style={{ font: "400 22px/1 var(--font-display)", letterSpacing: "-0.02em" }}>
                Launch week
              </span>
              <span style={{ font: "var(--type-meta)", color: "#8A8672" }}>
                {v.demo?.summary}
              </span>
              <div style={{ flex: "1" }} />
              <div style={{ width: "180px", height: "8px", borderRadius: "999px", background: "#ECEAD9", overflow: "hidden" }}>
                <div style={{ height: "100%", width: v.demo?.pct, background: "#92A96B", borderRadius: "999px", transition: "width 500ms var(--ease-standard)" }} />
              </div>
              <span style={{ font: "var(--weight-medium) 13px/1 var(--font-core)", minWidth: "36px" }}>
                {v.demo?.pctLabel}
              </span>
            </div>
            <div style={{ display: "grid", gridTemplateColumns: "repeat(auto-fit, minmax(240px, 1fr))", gap: "14px" }}>
              {(v.demo?.cols || []).map((col, i0) => (
                <Fragment key={col != null && typeof col === 'object' && (col.id ?? col.key) != null ? String(col.id ?? col.key) + ':' + i0 : i0}>
                  <div data-col={col.id} onDragOver={col.onOver} onDragLeave={col.onLeave} onDrop={col.onDrop} style={{ minHeight: "280px", padding: "12px", borderRadius: "16px", background: col.bg, border: `2px dashed ${col.dash ?? ''}`, transition: "background 160ms, border-color 160ms" }}>
                    <div style={{ display: "flex", alignItems: "center", gap: "8px", padding: "2px 4px 12px" }}>
                      <span style={{ width: "8px", height: "8px", borderRadius: "50%", background: col.dot }} />
                      <span style={{ font: "var(--weight-medium) 14px/1 var(--font-core)" }}>
                        {col.name}
                      </span>
                      <span style={{ font: "var(--type-label-sm)", color: "#8A8672" }}>
                        {col.count}
                      </span>
                    </div>
                    <div style={{ display: "flex", flexDirection: "column", gap: "10px" }}>
                      {(col.cards || []).map((c, i1) => (
                        <Fragment key={c != null && typeof c === 'object' && (c.id ?? c.key) != null ? String(c.id ?? c.key) + ':' + i1 : i1}>
                          <div draggable="true" onDragStart={c.onDragStart} onDragEnd={c.onDragEnd} data-card={c.id} style={{ padding: "12px", borderRadius: "12px", background: "#FFFFFF", border: "1px solid rgba(27,26,20,.08)", boxShadow: "0 2px 6px -3px rgba(27,26,20,.14)", cursor: "grab", opacity: c.opacity, transition: "box-shadow 160ms, transform 160ms" }} className={"tklandingh9"}>
                            <div style={{ display: "flex", alignItems: "center", gap: "6px", marginBottom: "8px" }}>
                              <span style={{ padding: "2px 7px", borderRadius: "6px", background: c.tagBg, font: "var(--weight-medium) 11px/1.4 var(--font-core)" }}>
                                {c.tag}
                              </span>
                              <div style={{ flex: "1" }} />
                              <button type="button" onClick={c.onNext} aria-label={c.nextLabel} title={c.nextLabel} style={{ display: c.nextDisplay, alignItems: "center", justifyContent: "center", width: "24px", height: "24px", border: "none", borderRadius: "7px", background: "#F5F4E9", cursor: "pointer", padding: "0" }}>
                                <DS.Icon name="arrow-right" size={13} color="#1B1A14" />
                              </button>
                            </div>
                            <label style={{ display: "flex", alignItems: "flex-start", gap: "9px", cursor: "pointer" }}>
                              <input type="checkbox" checked={c.done} onChange={c.onToggle} style={{ marginTop: "2px", width: "16px", height: "16px", accentColor: "#1B1A14", cursor: "pointer" }} />
                              <span style={{ font: "var(--weight-medium) 14px/1.35 var(--font-core)", color: c.color, textDecoration: c.deco }}>
                                {c.title}
                              </span>
                            </label>
                            <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", marginTop: "10px" }}>
                              <span style={{ font: "12px/1 var(--font-mono)", color: "#8A8672" }}>
                                {c.key}
                              </span>
                              <span style={{ display: "inline-flex", alignItems: "center", justifyContent: "center", width: "24px", height: "24px", borderRadius: "50%", background: c.avBg, font: "var(--weight-medium) 10px/1 var(--font-core)" }}>
                                {c.who}
                              </span>
                            </div>
                          </div>
                        </Fragment>
                      ))}
                      {col.isFirst ? (
                        <form onSubmit={v.demo?.onAdd} style={{ display: "flex", gap: "6px", margin: "0" }}>
                          <input value={v.demo?.draft} onChange={v.demo?.onDraft} placeholder="Add a task…" aria-label="New task" style={{ flex: "1", minWidth: "0", height: "36px", padding: "0 12px", borderRadius: "10px", border: "1px solid rgba(27,26,20,.12)", background: "#FFFFFF", font: "var(--type-body-sm)", color: "#1B1A14", outline: "none" }} />
                          <button type="submit" style={{ height: "36px", padding: "0 12px", border: "none", borderRadius: "10px", background: "#1B1A14", color: "#F5F4E9", font: "var(--weight-medium) 13px/1 var(--font-core)", cursor: "pointer" }}>
                            Add
                          </button>
                        </form>
                      ) : null}
                    </div>
                  </div>
                </Fragment>
              ))}
            </div>
          </div>
        </section>
        <div aria-hidden="true" style={{ maxWidth: "1180px", margin: "110px auto 0", padding: "0 24px", display: "flex", alignItems: "center", gap: "18px" }}>
          <span style={{ flex: "1", height: "1px", background: "rgba(27,26,20,.12)" }} />
          <img src="/brand/taskeni-mark.svg" alt="" style={{ width: "22px", height: "22px", display: "block", opacity: ".9" }} />
          <span style={{ flex: "1", height: "1px", background: "rgba(27,26,20,.12)" }} />
        </div>
        <section id="security" style={{ maxWidth: "1180px", margin: "0 auto", padding: "64px 24px 0" }}>
          <div data-reveal="" style={{ display: "grid", gridTemplateColumns: "repeat(auto-fit, minmax(320px, 1fr))", gap: "40px", alignItems: "center", padding: "44px", borderRadius: "28px", background: "#1B1A14", color: "#F5F4E9" }}>
            <div>
              <div style={{ font: "var(--type-eyebrow)", letterSpacing: "var(--tracking-caps)", textTransform: "uppercase", color: "#FBE77C" }}>
                Security
              </div>
              <h2 style={{ margin: "12px 0 0", font: "300 clamp(30px, 4vw, 46px)/1.08 var(--font-display)", letterSpacing: "-0.03em", textWrap: "balance" }}>
                Built so the wrong people never see the roadmap.
              </h2>
              <p style={{ margin: "14px 0 0", font: "var(--type-body)", color: "#CFCAB3", maxWidth: "46ch", textWrap: "pretty" }}>
                Guests see only the boards you share with them. Sign-in is protected the way you'd expect from a tool that holds your roadmap.
              </p>
            </div>
            <div style={{ display: "grid", gridTemplateColumns: "repeat(auto-fit, minmax(200px, 1fr))", gap: "10px" }}>
              {(v.security || []).map((sc, i0) => (
                <Fragment key={sc != null && typeof sc === 'object' && (sc.id ?? sc.key) != null ? String(sc.id ?? sc.key) + ':' + i0 : i0}>
                  <div style={{ display: "flex", gap: "10px", padding: "14px", borderRadius: "14px", background: "#2A2921" }}>
                    <DS.Icon name={sc.icon} size={17} color="#FBE77C" />
                    <div>
                      <div style={{ font: "var(--weight-medium) 14px/1.3 var(--font-core)" }}>
                        {sc.title}
                      </div>
                      <div style={{ font: "var(--type-meta)", color: "#CFCAB3", marginTop: "3px", textWrap: "pretty" }}>
                        {sc.body}
                      </div>
                    </div>
                  </div>
                </Fragment>
              ))}
            </div>
          </div>
        </section>
        <div aria-hidden="true" style={{ maxWidth: "1180px", margin: "110px auto 0", padding: "0 24px", display: "flex", alignItems: "center", gap: "18px" }}>
          <span style={{ flex: "1", height: "1px", background: "rgba(27,26,20,.12)" }} />
          <img src="/brand/taskeni-mark.svg" alt="" style={{ width: "22px", height: "22px", display: "block", opacity: ".9" }} />
          <span style={{ flex: "1", height: "1px", background: "rgba(27,26,20,.12)" }} />
        </div>
        <section id="switch" aria-labelledby="switch-h" style={{ maxWidth: "1180px", margin: "0 auto", padding: "64px 24px 0" }}>
          <div data-reveal="" style={{ display: "flex", alignItems: "flex-end", justifyContent: "space-between", gap: "24px", flexWrap: "wrap" }}>
            <div style={{ maxWidth: "640px" }}>
              <div style={{ font: "var(--type-eyebrow)", letterSpacing: "var(--tracking-caps)", textTransform: "uppercase", color: "#7A6400" }}>
                Switching from Trello
              </div>
              <h2 id="switch-h" style={{ margin: "12px 0 0", font: "300 clamp(34px, 4.6vw, 54px)/1.06 var(--font-display)", letterSpacing: "-0.03em", textWrap: "balance" }}>
                Moving from Trello? Keep the boards. Add the rest.
              </h2>
            </div>
            <a href="/compare/trello" style={{ display: "inline-flex", alignItems: "center", gap: "8px", height: "44px", padding: "0 18px", borderRadius: "12px", background: "#1B1A14", color: "#F5F4E9", font: "var(--weight-medium) 15px/1 var(--font-core)", textDecoration: "none" }}>
              Full comparison{" "}
              <DS.Icon name="arrow-right" size={15} color="#F5F4E9" />
            </a>
          </div>
          <div style={{ display: "grid", gridTemplateColumns: "repeat(auto-fit, minmax(260px, 1fr))", gap: "14px", marginTop: "40px" }}>
            <div data-reveal="" style={{ padding: "22px", borderRadius: "18px", background: "#FFFFFF", border: "1px solid rgba(27,26,20,.08)" }}>
              <h3 style={{ margin: "0", font: "400 22px/1.2 var(--font-display)" }}>
                Same boards, no retraining
              </h3>
              <p style={{ margin: "10px 0 0", font: "var(--type-body-sm)", color: "#5B5847", textWrap: "pretty" }}>
                Lists, cards, labels, checklists, due dates, and drag-and-drop work the way your team already expects.
              </p>
            </div>
            <div data-reveal="" style={{ padding: "22px", borderRadius: "18px", background: "#FFFFFF", border: "1px solid rgba(27,26,20,.08)" }}>
              <h3 style={{ margin: "0", font: "400 22px/1.2 var(--font-display)" }}>
                Table and Timeline included
              </h3>
              <p style={{ margin: "10px 0 0", font: "var(--type-body-sm)", color: "#5B5847", textWrap: "pretty" }}>
                Trello keeps Timeline and Table views on its Premium plan. In Taskeni they sit next to Board and List for everyone.
              </p>
            </div>
            <div data-reveal="" style={{ padding: "22px", borderRadius: "18px", background: "#FFFFFF", border: "1px solid rgba(27,26,20,.08)" }}>
              <h3 style={{ margin: "0", font: "400 22px/1.2 var(--font-display)" }}>
                Fewer Power-Ups to manage
              </h3>
              <p style={{ margin: "10px 0 0", font: "var(--type-body-sm)", color: "#5B5847", textWrap: "pretty" }}>
                Time tracking, custom fields, subtasks, dependencies, and recurring tasks are part of the product, not add-ons.
              </p>
            </div>
          </div>
        </section>
        <div aria-hidden="true" style={{ maxWidth: "1180px", margin: "110px auto 0", padding: "0 24px", display: "flex", alignItems: "center", gap: "18px" }}>
          <span style={{ flex: "1", height: "1px", background: "rgba(27,26,20,.12)" }} />
          <img src="/brand/taskeni-mark.svg" alt="" style={{ width: "22px", height: "22px", display: "block", opacity: ".9" }} />
          <span style={{ flex: "1", height: "1px", background: "rgba(27,26,20,.12)" }} />
        </div>
        <section id="faq" aria-labelledby="faq-h" style={{ maxWidth: "880px", margin: "0 auto", padding: "64px 24px 0" }}>
          <h2 id="faq-h" data-reveal="" style={{ margin: "0 0 28px", font: "300 clamp(34px, 4.6vw, 54px)/1.06 var(--font-display)", letterSpacing: "-0.03em", textAlign: "center" }}>
            Common questions
          </h2>
          <div style={{ display: "flex", flexDirection: "column", gap: "10px" }}>
            <details data-reveal="" style={{ padding: "18px 22px", borderRadius: "16px", background: "#FFFFFF", border: "1px solid rgba(27,26,20,.08)" }}>
              <summary style={{ cursor: "pointer", font: "var(--weight-medium) 17px/1.4 var(--font-core)", color: "#1B1A14" }}>
                Is Taskeni a good Trello alternative?
              </summary>
              <p style={{ margin: "12px 0 0", font: "var(--type-body)", color: "#5B5847", textWrap: "pretty" }}>
                Yes. Taskeni uses the same boards, lists, and cards, so your team keeps the way it already works. It adds Table and Timeline views, subtasks with blocked-by links, time tracking, custom fields, and recurring tasks without extra add-ons.
              </p>
            </details>
            <details data-reveal="" style={{ padding: "18px 22px", borderRadius: "16px", background: "#FFFFFF", border: "1px solid rgba(27,26,20,.08)" }}>
              <summary style={{ cursor: "pointer", font: "var(--weight-medium) 17px/1.4 var(--font-core)", color: "#1B1A14" }}>
                How do I move from Trello to Taskeni?
              </summary>
              <p style={{ margin: "12px 0 0", font: "var(--type-body)", color: "#5B5847", textWrap: "pretty" }}>
                Create a workspace, add a board for each Trello board, and recreate your lists. Invite your team by email, then move open cards over as tasks. Most teams start with one active board and bring the rest across as they finish.
              </p>
            </details>
            <details data-reveal="" style={{ padding: "18px 22px", borderRadius: "16px", background: "#FFFFFF", border: "1px solid rgba(27,26,20,.08)" }}>
              <summary style={{ cursor: "pointer", font: "var(--weight-medium) 17px/1.4 var(--font-core)", color: "#1B1A14" }}>
                Does Taskeni have a Kanban board?
              </summary>
              <p style={{ margin: "12px 0 0", font: "var(--type-body)", color: "#5B5847", textWrap: "pretty" }}>
                Yes. Board view is a Kanban board with drag-and-drop cards, task limits per list, and a completion list that closes tasks when they land in it.
              </p>
            </details>
            <details data-reveal="" style={{ padding: "18px 22px", borderRadius: "16px", background: "#FFFFFF", border: "1px solid rgba(27,26,20,.08)" }}>
              <summary style={{ cursor: "pointer", font: "var(--weight-medium) 17px/1.4 var(--font-core)", color: "#1B1A14" }}>
                Can I invite clients or freelancers?
              </summary>
              <p style={{ margin: "12px 0 0", font: "var(--type-body)", color: "#5B5847", textWrap: "pretty" }}>
                Yes. Invite them as guests to a single board. Guests only see the boards they are added to.
              </p>
            </details>
            <details data-reveal="" style={{ padding: "18px 22px", borderRadius: "16px", background: "#FFFFFF", border: "1px solid rgba(27,26,20,.08)" }}>
              <summary style={{ cursor: "pointer", font: "var(--weight-medium) 17px/1.4 var(--font-core)", color: "#1B1A14" }}>
                Is my data secure?
              </summary>
              <p style={{ margin: "12px 0 0", font: "var(--type-body)", color: "#5B5847", textWrap: "pretty" }}>
                Taskeni supports two-step verification with backup codes, private boards, expiring invite links, and sign-in protection against repeated wrong passwords. You can export your workspace or personal data at any time.
              </p>
            </details>
          </div>
        </section>
        <section style={{ maxWidth: "1180px", margin: "0 auto", padding: "130px 24px 0", textAlign: "center" }}>
          <div data-reveal="" style={{ position: "relative", padding: "70px 24px", borderRadius: "32px", background: "#FBE77C", overflow: "hidden" }}>
            {(v.ctaCards || []).map((cc, i0) => (
              <Fragment key={cc != null && typeof cc === 'object' && (cc.id ?? cc.key) != null ? String(cc.id ?? cc.key) + ':' + i0 : i0}>
                <div data-drift={cc.i} style={{ position: "absolute", left: cc.x, top: cc.y, padding: "8px 12px", borderRadius: "10px", background: "#FFFFFF", boxShadow: "0 12px 24px -14px rgba(27,26,20,.4)", font: "var(--weight-medium) 13px/1.3 var(--font-core)", transform: `rotate(${cc.r ?? ''})`, display: "flex", alignItems: "center", gap: "6px" }}>
                  <DS.Icon name="circle-check" size={14} color="#92A96B" />
                  {cc.label}
                </div>
              </Fragment>
            ))}
            <h2 style={{ position: "relative", margin: "0 auto", maxWidth: "14ch", font: "300 clamp(38px, 5.6vw, 68px)/1.02 var(--font-display)", letterSpacing: "-0.035em", textWrap: "balance" }}>
              Set up your first board in about a minute.
            </h2>
            <p style={{ position: "relative", margin: "16px auto 0", maxWidth: "44ch", font: "var(--type-body)", color: "#3E3B2E" }}>
              Free for small teams. Invite people when you're ready, and export your data whenever you like.
            </p>
            <div style={{ position: "relative", display: "flex", gap: "10px", justifyContent: "center", flexWrap: "wrap", marginTop: "28px" }}>
              <a href="https://app.taskeni.app/signup" style={{ display: "inline-flex", alignItems: "center", gap: "8px", height: "50px", padding: "0 24px", borderRadius: "12px", background: "#1B1A14", color: "#F5F4E9", font: "var(--weight-medium) 16px/1 var(--font-core)", textDecoration: "none" }} className={"tklandingha"}>
                Get started{" "}
                <DS.Icon name="arrow-right" size={16} color="#F5F4E9" />
              </a>
              <a href="https://app.taskeni.app/signin" style={{ display: "inline-flex", alignItems: "center", height: "50px", padding: "0 24px", borderRadius: "12px", background: "#FFFFFF", color: "#1B1A14", font: "var(--weight-medium) 16px/1 var(--font-core)", textDecoration: "none" }}>
                Sign in
              </a>
            </div>
          </div>
        </section>
      </div>
      
    </div>
  );
}
