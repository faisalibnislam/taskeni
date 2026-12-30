"use client";

/*
 * A row or a wide picture that people swipe on phones. Scrolling is the browser's own; this only makes
 * the area reachable by keyboard while it can scroll, and can start it at the far end.
 */
import { useEffect, useRef, useState, type CSSProperties, type ReactNode } from "react";

export function Swipe({ as: Tag = "div", className, style, label, fromEnd, children }: { as?: "div" | "ul"; className: string; style?: CSSProperties; label: string; fromEnd?: boolean; children: ReactNode }) {
  const ref = useRef<HTMLElement>(null);
  const [scrolls, setScrolls] = useState(false);
  useEffect(() => {
    const el = ref.current;
    if (!el) return undefined;
    let placed = false;
    const ro = new ResizeObserver(() => {
      const more = el.scrollWidth > el.clientWidth + 1;
      setScrolls(more);
      if (more && fromEnd && !placed) { placed = true; el.scrollLeft = el.scrollWidth; }
    });
    ro.observe(el);
    return () => ro.disconnect();
  }, [fromEnd]);
  const set = (el: HTMLElement | null) => { ref.current = el; };
  return <Tag ref={set} className={`bg-swipe ${className}`} style={style} {...(scrolls ? { tabIndex: 0, "aria-label": label, ...(Tag === "div" ? { role: "group" } : {}) } : {})}>{children}</Tag>;
}
