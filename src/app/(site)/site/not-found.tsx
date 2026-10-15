import { ButtonLink, PageHeader } from "@/site/ui";

export default function NotFound() {
  return (
    <PageHeader eyebrow="404" title="That page isn't here." intro="It may have moved, or the link has a typo. These are good places to start."
      actions={<div style={{ display: "flex", gap: 10, flexWrap: "wrap" }}><ButtonLink href="/">Home</ButtonLink><ButtonLink href="/help" tone="light">Help center</ButtonLink><ButtonLink href="/pricing" tone="light">Pricing</ButtonLink></div>} />
  );
}
