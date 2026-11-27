/*
 * The Team monitoring feature page (/features/team-monitoring), written for owners and admins: the
 * hero is the live page, then what it saves you, then one live screenshot per section of
 * src/site/content/features/team-monitoring.ts (in that file's order), questions and a closing
 * call to action. The screenshots are TeamScreen.jsx with sample people and numbers; each one
 * works on its own (tabs, periods, people, Brief me). Styles: ./team-feature.css.
 */
import { Faq, Icon, JsonLd, Markdown, PageHeader, Section, SITE_URL, StartButtons } from '@/site/ui';
import { inlineBold } from '@/site/FeatureTemplate';
import { PEOPLE } from './data';
import { TeamAlert, TeamScreen } from './TeamScreen';
import { TEAM_AVG_OPEN, recordOf } from './team-data';
import './team-feature.css';

const SAVES_ICONS = ['message-square', 'calendar', 'users'];

/** What each section of the content file shows, in order. `pair`: drawn half width beside the next one. */
const VISUALS = [
  { initial: { tab: 'people' } },
  { initial: { person: 'MR' } },
  { initial: { tab: 'today' } },
  { initial: { tab: 'boards' }, pair: true },
  { initial: { tab: 'insights' } },
  { initial: { tab: 'people', brief: true } },
  { alerts: true },
];

/** The Monday digest email, as convex/lib/emailTemplates.ts teamDigestEmail() lays it out. */
function Digest() {
  const mr = recordOf('MR', 30);
  return (
    <div className="tf-mail" role="img" aria-label="The Monday team digest email: what got done last week, hours logged, who needs support and which boards are at risk">
      <div className="tf-mail-top">
        {/* eslint-disable-next-line @next/next/no-img-element */}
        <img src="/brand/taskeni-mark.svg" alt="" width={28} height={28} />
        <span><b>Taskeni</b><small>Northwind this week: 16 done last week, 1 needs support, 1 board at risk</small></span>
        <em>Mon 8:00</em>
      </div>
      <div className="tf-mail-body">
        <p className="tf-mail-kicker">Northwind · Monday, November 30</p>
        <h4>Your team this week, Omar</h4>
        <p>16 done last week, 1 needs support, 1 board at risk.</p>
        <p className="tf-mail-muted">34 h logged last week (26 h billable).</p>
        <h5>Needs support</h5>
        <div className="tf-mail-item"><b>{PEOPLE.MR.name}</b><span>{Math.round(mr.rate * 100)}% on time over 30 days, {mr.overdueNow} overdue now</span></div>
        <h5>Boards at risk</h5>
        <div className="tf-mail-item"><b>Website relaunch</b><span>4 of 13 open overdue, 9 done in 14 days</span></div>
        <span className="tf-mail-btn">Open the Team page</span>
      </div>
    </div>
  );
}

function Alerts() {
  return (
    <div className="tf-alerts">
      <div className="tf-alerts-col">
        <p className="tf-label">Checked every hour</p>
        <TeamAlert still />
        <div className="tm-alert" data-still="" role="status">
          <span className="tf-board-dot" aria-hidden="true" />
          <span className="tm-alert-t"><b>Website relaunch</b> is at risk: 4 of 13 open tasks are overdue<small>Team monitoring · 2 hours ago</small></span>
        </div>
        <p className="tf-note">High load means {TEAM_AVG_OPEN * 1.5} or more open tasks when the team averages {TEAM_AVG_OPEN}. Alerts come as a notification and an email.</p>
      </div>
      <div className="tf-alerts-col">
        <p className="tf-label">Every Monday at 8:00</p>
        <Digest />
      </div>
    </div>
  );
}

function Copy({ s, id }) {
  return (
    <div className="tf-copy">
      <h2 id={id} className="tf-h2">{s.title}</h2>
      <div className="tf-copy-body">
        <div className="prose tf-prose"><Markdown text={s.body} /></div>
        {s.bullets?.length ? (
          <ul className="tf-bullets">
            {s.bullets.map((b) => <li key={b}><Icon name="check" size={16} color="#5E7A2E" style={{ marginTop: 3 }} /><span>{inlineBold(b)}</span></li>)}
          </ul>
        ) : null}
      </div>
    </div>
  );
}

export function TeamFeaturePage({ page, all }) {
  const crumbs = [{ href: '/', label: 'Home' }, { href: '/features', label: 'Features' }, { href: '/features/team-monitoring', label: page.nav }];
  const related = page.related.map((s) => all.find((p) => p.slug === s)).filter(Boolean);
  const rows = [];
  for (let i = 0; i < page.sections.length; i += 1) {
    const vis = VISUALS[i] || {};
    if (vis.pair && page.sections[i + 1]) { rows.push([i, i + 1]); i += 1; } else rows.push([i]);
  }
  return (
    <>
      <JsonLd data={{
        '@context': 'https://schema.org',
        '@type': 'BreadcrumbList',
        itemListElement: crumbs.map((c, i) => ({ '@type': 'ListItem', position: i + 1, name: c.label, item: SITE_URL + (c.href === '/' ? '' : c.href) })),
      }} />
      <JsonLd data={{ '@context': 'https://schema.org', '@type': 'FAQPage', mainEntity: page.faq.map((f) => ({ '@type': 'Question', name: f.q, acceptedAnswer: { '@type': 'Answer', text: f.a } })) }} />

      <PageHeader crumbs={crumbs} title={page.h1} intro={page.intro}
        actions={<><StartButtons secondary={{ href: '/pricing', label: 'See pricing' }} /><p className="tf-plan"><Icon name="circle-check" size={14} />On every plan, Free included. Only owners and admins see the whole team.</p></>}>
        <div className="tf-hero-shot"><TeamScreen initial={{ tab: 'people', alert: true }} height={600} /></div>
      </PageHeader>

      <Section labelledBy="tf-saves-h">
        <h2 id="tf-saves-h" className="tf-h2 tf-center">What it saves you</h2>
        <div className="tf-saves">
          {page.highlights.map((h, i) => (
            <div key={h.title} className="tf-save">
              <span className="tf-save-ic"><Icon name={SAVES_ICONS[i] || 'check'} size={18} /></span>
              <h3>{h.title}</h3>
              <p>{h.body}</p>
            </div>
          ))}
        </div>
      </Section>

      {rows.map((r) => (
        <Section key={r[0]} labelledBy={'tf-s' + r[0]}>
          {r.length === 2 ? (
            <div className="tf-duo">
              {r.map((i) => (
                <div key={i} className="tf-duo-col">
                  <Copy s={page.sections[i]} id={'tf-s' + i} />
                  <TeamScreen initial={VISUALS[i].initial} height={560} />
                </div>
              ))}
            </div>
          ) : (
            <>
              <Copy s={page.sections[r[0]]} id={'tf-s' + r[0]} />
              <div className="tf-shot">
                {VISUALS[r[0]]?.alerts ? <Alerts /> : <TeamScreen initial={VISUALS[r[0]]?.initial} height={VISUALS[r[0]]?.initial?.brief ? 640 : 600} />}
              </div>
            </>
          )}
        </Section>
      ))}

      <Faq items={page.faq} />

      {related.length ? (
        <Section labelledBy="tf-rel-h">
          <h2 id="tf-rel-h" className="tf-h3">Related</h2>
          <div className="tf-related">
            {related.map((p) => (
              <a key={p.slug} href={`${p.kind === 'team' ? '/teams' : '/features'}/${p.slug}`} className="tf-rel">
                <span className="tf-save-ic"><Icon name={p.icon} size={16} /></span>
                <span><b>{p.nav}</b><span>{p.intro}</span></span>
              </a>
            ))}
          </div>
        </Section>
      ) : null}

      <Section labelledBy="tf-end-h">
        <div className="tf-end">
          <h2 id="tf-end-h" className="tf-h2">Know where things stand before Monday’s meeting.</h2>
          <p className="tf-lead">Add your team, keep working as you do, and the page fills itself in.</p>
          <StartButtons align="center" secondary={{ href: '/pricing', label: 'See pricing' }} />
        </div>
      </Section>
    </>
  );
}
