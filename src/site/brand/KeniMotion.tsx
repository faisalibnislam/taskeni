"use client";

/* Keni AI's mark with the motion the app ships (src/styles/keni.css), started from buttons. */
import { useEffect, useState } from "react";
import { Icon as AppIcon } from "@/ds/icon/Icon.jsx";
import { PlayerIcon } from "./PlayerIcon";
import "@/styles/keni.css";

const STATES = [
  { id: "hi", label: "Hello", ms: 1000, when: "The Keni AI panel opens. The squares wave once." },
  { id: "idle", label: "Idle", ms: 0, when: "Keni AI is ready. The squares breathe in turn, 3.2 seconds a breath." },
  { id: "think", label: "Thinking", ms: 0, when: "A request is running. The squares trade sizes every 0.4 seconds." },
  { id: "ok", label: "Done", ms: 700, when: "The request worked. The squares hop and turn, and the stair flashes." },
  { id: "no", label: "Couldn’t do it", ms: 500, when: "The request failed. The mark shakes its head." },
] as const;
type State = (typeof STATES)[number];

export function KeniMotion() {
  const [picked, setPicked] = useState<State>(STATES[0]);
  const [run, setRun] = useState(0);
  const [playing, setPlaying] = useState(false);

  useEffect(() => {
    if (!playing || !picked.ms) return undefined;
    const id = setTimeout(() => setPlaying(false), picked.ms);
    return () => clearTimeout(id);
  }, [playing, picked, run]);

  const start = (s: State) => { setPicked(s); setRun((n) => n + 1); setPlaying(true); };
  const cls = playing && picked.id !== "think" ? (picked.id === "idle" ? " kn-idle" : ` kn-${picked.id}`) : "";
  return (
    <div className="bg-keni">
      <div className="bg-keni-stage">
        <span key={run} className={`kn-live${cls}`} {...(playing && picked.id === "think" ? { "data-keni-think": "" } : {})}>
          <AppIcon name="keni-ai" size={136} title="Keni AI mark" />
        </span>
      </div>
      <div className="bg-keni-side">
        <div className="bg-keni-states" role="group" aria-label="Keni AI mark states">
          {STATES.map((s) => (
            <button key={s.id} type="button" className="bg-seg" aria-pressed={picked.id === s.id} onClick={() => start(s)}>{s.label}</button>
          ))}
        </div>
        <p className="bg-keni-when" aria-live="polite">{picked.when}</p>
        <div className="bg-player" role="group" aria-label="Keni AI mark controls">
          <button type="button" className="tl-btn tl-btn-ink bg-play" onClick={() => (playing ? setPlaying(false) : start(picked))}>
            <PlayerIcon name={playing ? "stop" : "play"} />{playing ? "Stop" : "Play"}
          </button>
        </div>
        <p className="bg-reduced">Your device asks for less motion, so this mark stays still, as it does in the app.</p>
      </div>
    </div>
  );
}
