"use client";

/*
 * The top of the pricing page and the team-size calculator. They share one billing toggle, so
 * switching to Monthly updates every price on both. Prices come in as props (the live price list,
 * src/site/livePrices.ts); limits and credits come from src/shared/plans.ts. Styles: ./pricing.css.
 */
import { useState } from "react";
import { monthlyCredits, type Plan } from "@/shared/plans";
import { Icon, SIGNUP } from "@/site/ui";

const fmt = (n: number) => n.toLocaleString("en-US");
/** Dollars: whole amounts without cents, anything else with two decimals. */
const usd = (n: number) => {
  const r = Math.round(n * 100) / 100;
  return "$" + (Number.isInteger(r) ? fmt(r) : r.toLocaleString("en-US", { minimumFractionDigits: 2, maximumFractionDigits: 2 }));
};

const Minus = () => (
  <svg width="16" height="16" viewBox="0 0 24 24" aria-hidden="true" style={{ display: "block" }}><path d="M5 12h14" fill="none" stroke="currentColor" strokeWidth="1.75" strokeLinecap="round" /></svg>
);

const MAX_MEMBERS = 999;
const SLIDER_MAX = 100;

function savings(plans: Plan[]) {
  const pcts = plans
    .filter((p) => p.priceMonthly && p.priceYearly)
    .map((p) => Math.round((1 - p.priceYearly! / p.priceMonthly!) * 100))
    .filter((x) => x > 0);
  if (!pcts.length) return "";
  const max = Math.max(...pcts);
  return pcts.every((x) => x === max) ? `Save ${max}%` : `Save up to ${max}%`;
}

function BillingToggle({ yearly, setYearly, save }: { yearly: boolean; setYearly: (v: boolean) => void; save: string }) {
  return (
    <div className="pz-seg" role="group" aria-label="Billing period">
      <button type="button" aria-pressed={yearly} onClick={() => setYearly(true)}>Yearly{save ? <span className="pz-save">{save}</span> : null}</button>
      <button type="button" aria-pressed={!yearly} onClick={() => setYearly(false)}>Monthly</button>
    </div>
  );
}

const priceOf = (p: Plan, yearly: boolean) => (p.priceYearly == null ? 0 : yearly ? p.priceYearly : p.priceMonthly!);
const checkoutHref = (p: Plan) => (p.id === "free" ? SIGNUP : `${SIGNUP}?next=${encodeURIComponent("/settings/billing")}`);

function PlanCard({ plan, yearly, trialDays }: { plan: Plan; yearly: boolean; trialDays: number }) {
  const featured = plan.id === "pro";
  const price = priceOf(plan, yearly);
  const paid = plan.priceYearly != null;
  const cta = !plan.available ? `Ask about ${plan.name}` : !paid ? "Start free" : trialDays > 0 ? `Start ${trialDays}-day free trial` : `Choose ${plan.name}`;
  const href = plan.available ? checkoutHref(plan) : `/contact?topic=${plan.id}`;
  return (
    <article className="pz-plan" data-featured={featured ? "" : undefined} aria-labelledby={`plan-${plan.id}`}>
      <div className="pz-plan-top">
        <h3 id={`plan-${plan.id}`}>{plan.name}</h3>
        {!plan.available ? <span>Coming soon</span> : trialDays > 0 ? <span>{trialDays}-day free trial</span> : null}
      </div>
      <p className="pz-plan-tag">{plan.tagline}</p>
      <div>
        <div className="pz-price">
          <b key={`${plan.id}-${price}`} className="pz-num">{usd(price)}</b>
          <span>{paid ? "per member a month" : "forever"}</span>
        </div>
        <p className="pz-plan-note">
          {!paid ? (plan.memberLimit ? `Up to ${plan.memberLimit} members. No card needed.` : "No card needed.")
            : yearly ? `Billed yearly, ${usd(price * 12)} per member` : `Billed monthly. ${usd(plan.priceYearly!)} a month if billed yearly`}
        </p>
      </div>
      <a href={href} className={`site-btn ${featured ? "site-btn-white" : "site-btn-dark"}`}>{cta}</a>
      <ul>
        {plan.highlights.map((h) => <li key={h}><Icon name="check" size={16} strokeWidth={2} />{h}</li>)}
      </ul>
    </article>
  );
}

function Calculator({ plans, yearly, setYearly, save }: { plans: Plan[]; yearly: boolean; setYearly: (v: boolean) => void; save: string }) {
  const [members, setMembers] = useState(8);
  const set = (n: number) => setMembers(Math.max(1, Math.min(MAX_MEMBERS, Math.round(n) || 1)));
  const cheapestPaid = plans.find((p) => p.priceYearly != null);
  const yearlySaving = cheapestPaid ? (cheapestPaid.priceMonthly! - cheapestPaid.priceYearly!) * 12 * members : 0;
  return (
    <div className="pz-calc">
      <div className="pz-calc-in">
        <div>
          <label htmlFor="pz-members" className="pz-label">Members</label>
          <div className="pz-count">
            <button type="button" className="site-btn site-btn-light site-btn-sm" aria-label="One fewer member" onClick={() => set(members - 1)} disabled={members <= 1}><Minus /></button>
            <input id="pz-members" type="number" inputMode="numeric" min={1} max={MAX_MEMBERS} value={members} onChange={(e) => set(Number(e.target.value))} />
            <button type="button" className="site-btn site-btn-light site-btn-sm" aria-label="One more member" onClick={() => set(members + 1)} disabled={members >= MAX_MEMBERS}><Icon name="plus" size={16} /></button>
          </div>
        </div>
        <div>
          <input className="pz-range" type="range" min={1} max={SLIDER_MAX} value={Math.min(members, SLIDER_MAX)} onChange={(e) => set(Number(e.target.value))} aria-label="Members" aria-valuetext={`${members} members`} />
          <div className="pz-range-ends" aria-hidden="true"><span>1</span><span>25</span><span>50</span><span>75</span><span>{SLIDER_MAX}+</span></div>
        </div>
        <div>
          <div className="pz-label" style={{ marginBottom: 10 }}>Billing</div>
          <BillingToggle yearly={yearly} setYearly={setYearly} save={save} />
        </div>
        <p className="pz-meta">Guests are free on every plan and don’t count as members. Prices in US dollars; taxes may apply where you are.</p>
      </div>

      <div className="pz-calc-out" aria-live="polite">
        {plans.map((p) => {
          const paid = p.priceYearly != null;
          const price = priceOf(p, yearly);
          const fits = !p.memberLimit || members <= p.memberLimit;
          const month = price * members;
          const credits = monthlyCredits(p, members);
          return (
            <div key={p.id} className={`pz-row${fits ? "" : " pz-row-off"}`} data-featured={p.id === "pro" ? "" : undefined}>
              <div>
                <h3>{p.name}</h3>
                <p>{paid ? `${usd(price)} × ${fmt(members)} ${members === 1 ? "member" : "members"}` : p.memberLimit ? `Up to ${p.memberLimit} members` : "Free"}</p>
                {fits ? <p>{fmt(credits)} Keni AI credits a month</p> : null}
              </div>
              {fits ? (
                <>
                  <div className="pz-row-v">
                    <b key={`${p.id}-m-${month}`} className="pz-num">{usd(month)}</b>
                    <span className="pz-row-k">a month{paid && yearly ? ", billed yearly" : ""}</span>
                  </div>
                  <div className="pz-row-v">
                    <b key={`${p.id}-y-${month}`} className="pz-num">{usd(month * 12)}</b>
                    <span className="pz-row-k">a year</span>
                  </div>
                </>
              ) : (
                <span className="pz-row-note">Free is for teams of up to {p.memberLimit} members. Pro and Business have no limit.</span>
              )}
            </div>
          );
        })}
        {cheapestPaid && yearlySaving > 0 ? (
          <p className="pz-calc-sum">
            {yearly ? `Paying yearly saves ${usd(yearlySaving)} a year on ${cheapestPaid.name} for ${fmt(members)} ${members === 1 ? "member" : "members"}.`
              : `Switch to yearly and save ${usd(yearlySaving)} a year on ${cheapestPaid.name}.`}
          </p>
        ) : null}
      </div>
    </div>
  );
}

export function PricingPlans({ plans, trialDays }: { plans: Plan[]; trialDays: number }) {
  const [yearly, setYearly] = useState(true);
  const save = savings(plans);
  return (
    <>
      <header className="site-sec site-sec-head">
        <div className="site-sec-in" style={{ maxWidth: 1180 }}>
          <div className="pz-head">
            <h1 className="pz-title">Free for 10. Fair after that.</h1>
            <p className="pz-lead">Every plan has every view, unlimited boards, the integrations and the apps. Paid plans add room for more people, automations, reports, client links and more Keni AI credits.</p>
          </div>
          <div className="pz-bar">
            <BillingToggle yearly={yearly} setYearly={setYearly} save={save} />
            <span className="pz-meta">Prices per member a month, in US dollars. Guests are free.</span>
          </div>
          <div className="pz-plans">
            {plans.map((p) => <PlanCard key={p.id} plan={p} yearly={yearly} trialDays={p.id === "pro" ? trialDays : 0} />)}
          </div>
          <div className="pz-foot">
            <p className="pz-meta">Taxes may apply where you are. Change plans or cancel any time from Settings.</p>
            <a className="pz-meta" href="#compare-h">Compare every feature</a>
          </div>
        </div>
      </header>

      <section className="site-sec" aria-labelledby="calc-h">
        <div className="site-sec-in" style={{ maxWidth: 1180 }}>
          <div className="pz-head">
            <h2 id="calc-h" className="pz-h2">What your team would pay.</h2>
            <p className="pz-lead">Set how many members you have. Prices follow the billing period you pick.</p>
          </div>
          <Calculator plans={plans} yearly={yearly} setYearly={setYearly} save={save} />
        </div>
      </section>
    </>
  );
}
