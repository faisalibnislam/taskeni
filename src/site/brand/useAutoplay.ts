"use client";

/*
 * Whether something that moves by itself should be moving: yes by default, no when the device asks for
 * less motion, and whatever the visitor last chose after that. `running` is also false off screen;
 * give `watch` to the element as its ref.
 */
import { useEffect, useState } from "react";
import { useReducedMotion } from "@/site/landing/bits";

export function useAutoplay() {
  const [el, watch] = useState<HTMLElement | null>(null);
  const reduce = useReducedMotion();
  const [choice, setPlaying] = useState<boolean | null>(null);
  const [seen, setSeen] = useState(false);
  useEffect(() => {
    if (!el) return undefined;
    const io = new IntersectionObserver(([e]) => setSeen(e.isIntersecting), { threshold: 0.35 });
    io.observe(el);
    return () => io.disconnect();
  }, [el]);
  const playing = choice ?? !reduce;
  return { watch, playing, running: playing && seen, setPlaying };
}
