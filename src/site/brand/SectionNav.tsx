"use client";

/*
 * The brand page's section list: a sticky rail on wide screens, a sticky "Jump to section" menu below
 * 1100px. Plain anchor links do the moving, so refresh, direct links, Back and Forward are the browser's
 * own; scrolling only changes which link is marked, never the address or the history.
 */
import { useEffect, useRef, useState } from "react";
import { Icon } from "@/site/ui";
import { SECTIONS } from "./data";
import { stairAt } from "./logoMotion";

/** How much of the guide has been read, drawn as the mark's stair being climbed. */
function Progress({ p, size }: { p: number; size: number }) {
  return (
    <svg className="bg-climb" width={size} height={size} viewBox="0 0 512 512" aria-hidden="true">
      <rect width="512" height="512" rx="117.16" fill="#F8E77F" />
      {stairAt(1).map((r, i) => <rect key={i} x={r.x} y={r.y} width={r.w} height={r.h} fill="#EBD86B" />)}
      {stairAt(p).map((r, i) => <rect key={i} x={r.x} y={r.y} width={r.w} height={r.h} fill="#000" />)}
    </svg>
  );
}

/** The section being read: the last heading that has passed the upper third of the window. */
function useCurrentSection() {
  const [current, setCurrent] = useState<string>(SECTIONS[0].id);
  const [read, setRead] = useState(0);
  useEffect(() => {
    let queued = 0;
    const update = () => {
      queued = 0;
      const line = window.innerHeight / 3;
      const atEnd = window.innerHeight + window.scrollY >= document.documentElement.scrollHeight - 2;
      let id: string = SECTIONS[0].id;
      for (const s of SECTIONS) {
        const top = document.getElementById(s.id)?.getBoundingClientRect().top;
        if (atEnd || (top !== undefined && top <= line)) id = s.id;
      }
      setCurrent(id);
      const body = document.querySelector(".bg-body")?.getBoundingClientRect();
      if (body) setRead(Math.round(Math.min(1, Math.max(0, (line - body.top) / (body.height - window.innerHeight + line))) * 200) / 200);
    };
    const queue = () => { if (!queued) queued = requestAnimationFrame(update); };
    update();
    window.addEventListener("scroll", queue, { passive: true });
    window.addEventListener("resize", queue);
    return () => { cancelAnimationFrame(queued); window.removeEventListener("scroll", queue); window.removeEventListener("resize", queue); };
  }, []);
  return { current, read };
}

export function SectionNav() {
  const { current, read } = useCurrentSection();
  const [open, setOpen] = useState(false);
  const menu = useRef<HTMLDivElement>(null);
  const button = useRef<HTMLButtonElement>(null);

  useEffect(() => {
    if (!open) return undefined;
    const onKey = (e: KeyboardEvent) => { if (e.key === "Escape") { setOpen(false); button.current?.focus(); } };
    const onDown = (e: PointerEvent) => { if (!menu.current?.contains(e.target as Node)) setOpen(false); };
    window.addEventListener("keydown", onKey);
    window.addEventListener("pointerdown", onDown);
    return () => { window.removeEventListener("keydown", onKey); window.removeEventListener("pointerdown", onDown); };
  }, [open]);

  // The browser follows the link; then the keyboard and screen reader continue from that heading.
  const go = (id: string) => {
    setOpen(false);
    setTimeout(() => document.getElementById(`${id}-title`)?.focus({ preventScroll: true }), 0);
  };
  const links = SECTIONS.map((s) => (
    <li key={s.id}><a href={`#${s.id}`} aria-current={current === s.id ? "location" : undefined} onClick={() => go(s.id)}>{s.label}</a></li>
  ));
  const label = SECTIONS.find((s) => s.id === current)?.label;
  return (
    <>
      <nav className="bg-rail" aria-label="Brand guidelines sections"><Progress p={read} size={52} /><ul>{links}</ul></nav>
      <div className="bg-jump" ref={menu}>
        <button ref={button} type="button" className="bg-jump-btn" aria-expanded={open} aria-controls="bg-jump-list" onClick={() => setOpen(!open)}>
          <Progress p={read} size={28} /><span><span className="bg-jump-pre">Jump to section</span> <b>{label}</b></span>
          <Icon name="chevron-down" size={16} />
        </button>
        <nav id="bg-jump-list" className="bg-jump-list" aria-label="Jump to section" hidden={!open}><ul>{links}</ul></nav>
      </div>
    </>
  );
}
