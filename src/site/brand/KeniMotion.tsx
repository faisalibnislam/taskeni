"use client";

/*
 * Keni AI's mark with the motion the app ships (src/styles/keni.css). It goes through its states by
 * itself, one after another. Picking a state repeats that one.
 */
import { useEffect, useState } from "react";
import { Icon as AppIcon } from "@/ds/icon/Icon.jsx";
import { PlayerIcon } from "./PlayerIcon";
import { useAutoplay } from "./useAutoplay";
import "@/styles/keni.css";

/** `round` is how long a state shows before it repeats or gives way: the app's own time plus a rest. */
const STATES = [
  { id: "hi", label: "Hello", round: 2000, when: "The Keni AI panel opens. The squares wave once." },
  { id: "idle", label: "Idle", round: 3800, when: "Keni AI is ready. The squares breathe in turn, 3.2 seconds a breath." },
  { id: "think", label: "Thinking", round: 3600, when: "A request is running. The squares trade sizes every 0.4 seconds." },
  { id: "ok", label: "Done", round: 1800, when: "The request worked. The squares hop and turn, and the stair flashes." },
  { id: "no", label: "Couldn’t do it", round: 1600, when: "The request failed. The mark shakes its head." },
] as const;

export function KeniMotion() {
  const { watch, playing, running, setPlaying } = useAutoplay();
  const [at, setAt] = useState(0);
  const [tour, setTour] = useState(true);
  const [run, setRun] = useState(0);
  const state = STATES[at];

  useEffect(() => {
    if (!running) return undefined;
    const id = setTimeout(() => {
      if (tour) setAt((i) => (i + 1) % STATES.length);
      setRun((n) => n + 1);
    }, state.round);
    return () => clearTimeout(id);
  }, [running, run, state, tour]);

  const pick = (i: number) => { setAt(i); setTour(false); setRun((n) => n + 1); setPlaying(true); };
  const cls = running && state.id !== "think" ? (state.id === "idle" ? " kn-idle" : ` kn-${state.id}`) : "";
  // Idle and Thinking repeat on their own; starting them again would make them stutter.
  const steady = state.id === "idle" || state.id === "think";
  return (
    <div className="bg-keni" ref={watch}>
      <div className="bg-keni-stage">
        <span key={steady ? state.id : run} className={`kn-live${cls}`} {...(running && state.id === "think" ? { "data-keni-think": "" } : {})}>
          <AppIcon name="keni-ai" size={136} title="Keni AI mark" />
        </span>
      </div>
      <div className="bg-keni-side">
        <div className="bg-keni-states" role="group" aria-label="Keni AI mark states">
          {STATES.map((s, i) => <button key={s.id} type="button" className="bg-seg" aria-pressed={at === i} onClick={() => pick(i)}>{s.label}</button>)}
        </div>
        {/* Every line holds the space, so nothing moves as the states change. */}
        <div className="bg-keni-when">{STATES.map((s, i) => <p key={s.id} data-on={at === i ? "" : undefined}>{s.when}</p>)}</div>
        <div className="bg-player" role="group" aria-label="Keni AI mark controls">
          <button type="button" className="tl-btn tl-btn-ink bg-play" onClick={() => setPlaying(!playing)}>
            <PlayerIcon name={playing ? "pause" : "play"} />{playing ? "Pause" : "Play"}
          </button>
          {tour ? null : <button type="button" className="tl-btn tl-btn-soft" onClick={() => { setTour(true); setPlaying(true); }}>Play all states</button>}
        </div>
        <p className="bg-reduced">Your device asks for less motion, so this mark stays still, as it does in the app.</p>
      </div>
    </div>
  );
}
