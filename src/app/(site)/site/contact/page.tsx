import type { Metadata } from "next";
import { Suspense } from "react";
import { ContactForm } from "@/site/ContactForm";
import { ContactTopic } from "@/site/ContactTopic";
import { Icon, PageHeader, Section, SUPPORT_EMAIL, T } from "@/site/ui";
import { COMPANY } from "@/shared/company";

export const metadata: Metadata = {
  title: "Contact",
  description: "Questions about Taskeni, plans, security, or your data? Write to us and a person will answer, usually within a working day.",
  alternates: { canonical: "/contact" },
};

const ENDPOINT = (process.env.NEXT_PUBLIC_CONVEX_SITE_URL || "") + "/contact";

export default function ContactPage() {
  return (
    <>
      <PageHeader eyebrow="Contact" title="Talk to a person." intro="Questions about Taskeni, plans, security, or your data. We usually reply within a working day." />
      <Section style={{ paddingTop: 48 }}>
        <div className="site-two" style={{ alignItems: "start" }}>
          <Suspense fallback={<ContactForm endpoint={ENDPOINT} />}>
            <ContactTopic endpoint={ENDPOINT} />
          </Suspense>
          <div style={{ display: "grid", gap: 12 }}>
            {[
              ["mail", "Email", <>Write to <a href={`mailto:${SUPPORT_EMAIL}`}>{SUPPORT_EMAIL}</a> from anywhere.</>],
              ["book-open", "Help center", <>Step-by-step guides in the <a href="/help">help center</a>.</>],
              ["shield", "Security reports", <>See <a href="/security">Security</a> for responsible disclosure.</>],
              ["mail", "Mailing address", <>{COMPANY.name}<br />{COMPANY.street}<br />{COMPANY.city}, {COMPANY.region} {COMPANY.postalCode}<br />{COMPANY.country}<br />Taskeni is operated by <a href={COMPANY.website} rel="noopener">{COMPANY.name}</a>.</>],
              ["star", "Pro and Business", <>Paid plans are on sale in Settings → Plan &amp; billing. For questions about Pro, Business, or a larger team, pick the plan in the form.</>],
            ].map(([icon, title, body]) => (
              <div key={String(title)} className="site-card" style={{ display: "flex", gap: 14 }}>
                <span style={{ display: "inline-flex", alignItems: "center", justifyContent: "center", width: 36, height: 36, borderRadius: "var(--radius-control)", background: "var(--s-page)", flex: "0 0 auto" }}><Icon name={String(icon)} size={16} color="#1E2120" /></span>
                <div><h2 style={{ margin: 0, font: "var(--weight-medium) 16px/1.3 var(--font-core)" }}>{title}</h2><p style={{ ...T.body, marginTop: 4 }}>{body}</p></div>
              </div>
            ))}
          </div>
        </div>
      </Section>
    </>
  );
}
