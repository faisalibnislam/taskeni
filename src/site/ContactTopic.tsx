"use client";

/* Reads ?topic= (from the pricing page's "Ask about Pro") to preselect the form's topic. */
import { useSearchParams } from "next/navigation";
import { ContactForm } from "./ContactForm";

export function ContactTopic({ endpoint }: { endpoint: string }) {
  const topic = useSearchParams().get("topic") || undefined;
  return <ContactForm key={topic} endpoint={endpoint} initialTopic={topic} />;
}
