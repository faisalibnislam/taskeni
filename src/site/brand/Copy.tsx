"use client";

/* Copy buttons with spoken and visible feedback. */
import { useEffect, useRef, useState } from "react";
import { Icon } from "@/site/ui";

type Result = "copied" | "failed" | null;

function useCopy() {
  const [result, setResult] = useState<Result>(null);
  const timer = useRef<ReturnType<typeof setTimeout> | undefined>(undefined);
  useEffect(() => () => clearTimeout(timer.current), []);
  const copy = async (text: string) => {
    let r: Result = "copied";
    try { await navigator.clipboard.writeText(text); } catch { r = "failed"; }
    setResult(r);
    clearTimeout(timer.current);
    timer.current = setTimeout(() => setResult(null), 1600);
  };
  return { result, copy };
}

/** A value people can select or copy. `what` names it for screen readers: "Yellow HEX". */
export function CopyValue({ value, what }: { value: string; what: string }) {
  const { result, copy } = useCopy();
  return (
    <span className="bg-copy-wrap">
      <button type="button" className="bg-copy" data-result={result ?? undefined} aria-label={`Copy ${what}, ${value}`} onClick={() => copy(value)}>
        <span className="bg-copy-v">{value}</span>
        <Icon name={result === "copied" ? "check" : "copy"} size={13} />
      </button>
      <span role="status" className="bg-copy-note">{result === "copied" ? "Copied" : result === "failed" ? "Select the text to copy it" : ""}</span>
    </span>
  );
}

/** Copies a link to one section of this page. */
export function CopyLink({ id, label }: { id: string; label: string }) {
  const { result, copy } = useCopy();
  return (
    <button type="button" className="tl-btn tl-btn-soft bg-link" aria-label={`Copy link to ${label}`} onClick={() => copy(`${window.location.origin}${window.location.pathname}#${id}`)}>
      <Icon name={result === "copied" ? "check" : "link"} size={14} />
      <span role="status">{result === "copied" ? "Copied" : result === "failed" ? "Couldn’t copy" : "Copy link"}</span>
    </button>
  );
}
