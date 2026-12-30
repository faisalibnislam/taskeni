"use client";

/* A type specimen that reports the size it is drawn at right now. Before scripts run it shows the documented values. */
import { useEffect, useRef, useState, type CSSProperties, type ReactNode } from "react";

const n = (v: string, digits: number) => String(Number(parseFloat(v).toFixed(digits)));
const WEIGHT: Record<string, string> = { "300": "Light 300", "400": "Regular 400", "500": "Medium 500", "600": "SemiBold 600" };

export function Measured({ children, style, note }: { children: ReactNode; style: CSSProperties; note: string }) {
  const ref = useRef<HTMLParagraphElement>(null);
  const [now, setNow] = useState<string[] | null>(null);
  useEffect(() => {
    const el = ref.current;
    if (!el) return undefined;
    const ro = new ResizeObserver(() => {
      const c = getComputedStyle(el);
      setNow([`${n(c.fontSize, 1)} px`, `${n(c.lineHeight, 1)} px line`, c.letterSpacing === "normal" ? "No tracking" : `${n(c.letterSpacing, 2)} px tracking`, WEIGHT[c.fontWeight] ?? c.fontWeight]);
    });
    ro.observe(el);
    return () => ro.disconnect();
  }, []);
  return (
    <>
      <p ref={ref} className="bg-spec-sample" style={style}>{children}</p>
      <p className="bg-spec-now">{now ? now.map((x) => <span key={x}>{x}</span>) : <span>{note}</span>}</p>
    </>
  );
}
