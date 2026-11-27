import type { Metadata } from "next";
import type { ReactNode } from "react";
import { Suspense } from "react";
import { ContactForm } from "@/site/ContactForm";
import { ContactTopic } from "@/site/ContactTopic";
import { CrumbsLd, PageTop } from "@/site/landing/pages/bits";
import { Icon, SUPPORT_EMAIL } from "@/site/ui";
import { COMPANY, COMPANY_ADDRESS } from "@/shared/company";

export const metadata: Metadata = {
  title: { absolute: "Contact Taskeni about support, plans and security" },
  description: "Questions about Taskeni, plans, security or your data? Write to us and a person answers, usually within a working day. You can also email support directly.",
  alternates: { canonical: "/contact" },
};

const ENDPOINT = (process.env.NEXT_PUBLIC_CONVEX_SITE_URL || "") + "/contact";
const CRUMBS = [{ href: "/", label: "Home" }, { href: "/contact", label: "Contact" }];

const WAYS: { icon: string; title: string; body: ReactNode }[] = [
  { icon: "mail", title: "Email", body: <>Write to <a href={`mailto:${SUPPORT_EMAIL}`}>{SUPPORT_EMAIL}</a>.</> },
  { icon: "book-open", title: "Help center", body: <>Step-by-step guides in the <a href="/help">help center</a>.</> },
  { icon: "shield", title: "Security reports", body: <>How to report an issue is on the <a href="/security#report-a-security-issue">Security</a> page.</> },
  { icon: "star", title: "Pro and Business", body: <>Upgrade in Settings → Plan &amp; billing. For questions about a plan or a larger team, pick the plan as the topic.</> },
  { icon: "mail", title: "Mailing address", body: <>Taskeni is operated by <a href={COMPANY.website} rel="noopener">{COMPANY.name}</a>, {COMPANY_ADDRESS}.</> },
];

export default function ContactPage() {
  return (
    <>
      <CrumbsLd crumbs={CRUMBS} />
      <PageTop crumbs={CRUMBS} title="Talk to a person" intro="Ask about Taskeni, plans, security or your data. We usually reply within a working day.">
        <div className="mp-contact">
          <Suspense fallback={<ContactForm endpoint={ENDPOINT} />}>
            <ContactTopic endpoint={ENDPOINT} />
          </Suspense>
          <div className="mp-ways">
            {WAYS.map((w) => (
              <div key={w.title} className="mp-tile mp-way">
                <span className="mp-mark"><Icon name={w.icon} size={16} color="#1E2120" /></span>
                <div><h2 className="mp-h4">{w.title}</h2><p className="mp-body" style={{ marginTop: 2 }}>{w.body}</p></div>
              </div>
            ))}
          </div>
        </div>
      </PageTop>
    </>
  );
}
