/* Generated from Taskeni Main App.dc.html by scripts/convert-dc.mjs. Edit the generator or regenerate rather than hand-editing structure. */
/* eslint-disable */
import { Fragment } from 'react';
import { DS } from '@/ds';

export default function LiftOn({ v }) {
  return (
    <div style={{ position: "fixed", inset: "0", zIndex: "90", pointerEvents: "none" }}>
        <div style={{ position: "absolute", top: "0", left: "0", width: v.lift?.w, transform: v.lift?.transform, transition: v.lift?.transition, willChange: "transform" }}>
          {v.lift?.isCard ? (
            <DS.TaskCard title={v.lift?.card?.title} id={v.lift?.card?.key} labels={v.lift?.card?.labels} priority={v.lift?.card?.priority} due={v.lift?.card?.due} dueStatus={v.lift?.card?.dueStatus} assignees={v.lift?.card?.assignees} comments={v.lift?.card?.comments} attachments={v.lift?.card?.attachments} checklist={v.lift?.card?.checklist} recurrence={v.lift?.card?.recurrence} cover={v.lift?.card?.cover} done={v.lift?.card?.done} dragging={true} />
          ) : null}
          {v.lift?.isList ? (
            <div style={{ padding: "10px 12px", borderRadius: "var(--radius-2xl)", background: "var(--surface-default)", border: "1px solid var(--border-accent)", boxShadow: "var(--shadow-drag)", display: "flex", alignItems: "center", gap: "8px" }}>
              <span style={{ width: "7px", height: "7px", borderRadius: "50%", background: "var(--data-4)" }} />
              <span style={{ font: "var(--weight-medium) var(--text-sm)/1 var(--font-core)" }}>
                {v.lift?.listName}
              </span>
              <span style={{ font: "var(--type-label-sm)", color: "var(--text-tertiary)" }}>
                {v.lift?.listCount}
              </span>
            </div>
          ) : null}
        </div>
        {v.lift?.showHint ? (
          <div style={{ position: "absolute", left: "50%", bottom: "22px", transform: "translateX(-50%)", padding: "7px 12px", borderRadius: "var(--radius-pill)", background: "var(--surface-inverse)", color: "var(--text-inverse)", font: "var(--type-label)", whiteSpace: "nowrap", boxShadow: "var(--shadow-popover)" }}>
            {v.lift?.hint}
          </div>
        ) : null}
      </div>
  );
}
