/* Generated from Taskeni Main App.dc.html by scripts/convert-dc.mjs, and maintained by hand since. */
import { Fragment } from 'react';
import { DS } from '@/ds';
import Booting from './Booting';
import Onboarding from './Onboarding';
import ShowApp from './ShowApp';
import LiftOn from './LiftOn';
import TaskOpen from './TaskOpen';
import { LabelRows, ProofImage } from '../features';

export default function View({ v }) {
  return (
    <>
    {v.booting ? <Booting v={v} /> : null}
    {v.onboarding ? <Onboarding v={v} /> : null}
    {v.showApp ? <ShowApp v={v} /> : null}
    {v.lift?.on ? <LiftOn v={v} /> : null}
    {v.task?.open ? <TaskOpen v={v} /> : null}
    <input type="file" multiple={true} id="tk-file-input" onChange={v.task?.onFilesPicked} style={{ display: "none" }} />
    <DS.FilePreviewOverlay open={v.preview?.open} name={v.preview?.name} meta={v.preview?.meta} index={v.preview?.index} total={v.preview?.total} onClose={v.preview?.onClose} onPrev={v.preview?.onPrev} onNext={v.preview?.onNext}>
      {v.preview?.isImage ? (
        <div style={{ display: "flex", flexDirection: "column", alignItems: "center", gap: "12px", padding: "12px" }}>
          <ProofImage v={v} />
          <div style={{ display: "flex", alignItems: "center", gap: "8px", flexWrap: "wrap", justifyContent: "center" }}>
            <DS.Button variant="secondary" size="sm" onClick={v.preview?.onZoomOut}>
              Zoom out
            </DS.Button>
            <DS.Button variant="secondary" size="sm" onClick={v.preview?.onFit}>
              Fit to screen
            </DS.Button>
            <DS.Button variant="secondary" size="sm" onClick={v.preview?.onZoomIn}>
              Zoom in
            </DS.Button>
            <DS.Button variant="subtle" size="sm" iconLeft="download" onClick={v.preview?.onDownload}>
              Download
            </DS.Button>
          </div>
        </div>
      ) : null}
      {v.preview?.isPdf ? (
        <div style={{ display: "flex", flexDirection: "column", gap: "12px", padding: "12px" }}>
          {" "}{v.preview?.pdfNode}{" "}
          <span style={{ font: "var(--type-meta)", color: "var(--text-inverse-secondary)" }}>
            Document navigation comes from your browser’s built-in PDF viewer.
          </span>
        </div>
      ) : null}
      {v.preview?.isVideo ? (
        <div style={{ padding: "12px" }}>
          {" "}{v.preview?.videoNode}{" "}
        </div>
      ) : null}
      {v.preview?.isText ? (
        <pre style={{ margin: "0", padding: "20px", maxHeight: "62vh", overflow: "auto", background: "var(--surface-default)", color: "var(--text-primary)", borderRadius: "var(--radius-lg)", font: "var(--type-mono)", whiteSpace: "pre-wrap", textAlign: "left" }}>
          {v.preview?.text}
        </pre>
      ) : null}
      {v.preview?.isOther ? (
        <div style={{ padding: "32px", textAlign: "center", background: "var(--surface-default)", borderRadius: "var(--radius-lg)" }}>
          <div style={{ font: "var(--weight-medium) var(--text-md)/1.4 var(--font-core)", marginBottom: "8px" }}>
            {v.preview?.name}
          </div>
          <div style={{ font: "var(--type-body-sm)", color: "var(--text-secondary)", marginBottom: "16px" }}>
            {v.preview?.meta}
          </div>
          <div style={{ font: "var(--type-body-sm)", color: "var(--text-secondary)", marginBottom: "20px", maxWidth: "46ch", marginLeft: "auto", marginRight: "auto", textWrap: "pretty" }}>
            No preview for this file type. Download it to open it in its own app.
          </div>
          <DS.Button variant="primary" iconLeft="download" onClick={v.preview?.onDownload}>
            Download file
          </DS.Button>
        </div>
      ) : null}
    </DS.FilePreviewOverlay>
    <DS.Dialog open={v.rec?.open} title={v.rec?.title} description={v.rec?.description} width="560px" footer={v.rec?.footer} onClose={v.rec?.onClose}>
      <div style={{ display: "flex", flexDirection: "column", gap: "16px" }}>
        <DS.Select label="Repeats" style={{ maxWidth: "none" }} value={v.rec?.freq} options={v.rec?.freqOptions} onChange={v.rec?.onFreq} />
        {v.rec?.showWeekdays ? (
          <div>
            <div style={{ font: "var(--type-label)", color: "var(--text-secondary)", marginBottom: "8px" }}>
              On these days
            </div>
            <div className="tk-daypick" role="group" aria-label="On these days">
              {(v.rec?.weekdays || []).map((d) => (
                <button className="tkh1" key={d.label} type="button" aria-pressed={d.on} title={d.title} aria-label={d.title} onClick={d.onToggle}>{d.label}</button>
              ))}
            </div>
          </div>
        ) : null}
        {v.rec?.showInterval ? (
          <div style={{ display: "flex", gap: "12px" }}>
            <div style={{ flex: "1" }}>
              <DS.Input label="Every" value={v.rec?.interval} type="number" onChange={v.rec?.onInterval} />
            </div>
            <div style={{ flex: "1" }}>
              <DS.Select label="Unit" style={{ maxWidth: "none" }} value={v.rec?.unit} options={v.rec?.unitOptions} onChange={v.rec?.onUnit} />
            </div>
          </div>
        ) : null}
        {v.rec?.showMonthDay ? (
          <div>
            <DS.Input label="Day of the month" value={v.rec?.monthDay} type="number" onChange={v.rec?.onMonthDay} hint={v.rec?.monthDayHint} />
          </div>
        ) : null}
        <div style={{ display: "flex", gap: "12px", flexWrap: "wrap" }}>
          <div style={{ flex: "1", minWidth: "180px" }}>
            <DS.DateField label="Starting" value={v.rec?.startDate} today={v.rec?.todayISO} onChange={v.rec?.onStartDate} />
          </div>
          <div style={{ flex: "1", minWidth: "180px" }}>
            <DS.Input label="Time" value={v.rec?.time} type="time" onChange={v.rec?.onTime} />
          </div>
        </div>
        <div style={{ display: "flex", gap: "12px", flexWrap: "wrap" }}>
          <div style={{ flex: "1", minWidth: "180px" }}>
            <DS.Select label="Ends" style={{ maxWidth: "none" }} value={v.rec?.endType} options={v.rec?.endOptions} onChange={v.rec?.onEndType} />
          </div>
          {v.rec?.showEndDate ? (
            <div style={{ flex: "1", minWidth: "180px" }}>
              <DS.DateField label="End date" value={v.rec?.endDate} today={v.rec?.todayISO} onChange={v.rec?.onEndDate} />
            </div>
          ) : null}
          {v.rec?.showEndCount ? (
            <div style={{ flex: "1", minWidth: "180px" }}>
              <DS.Input label="Number of occurrences" value={v.rec?.endCount} type="number" onChange={v.rec?.onEndCount} />
            </div>
          ) : null}
        </div>
        <div style={{ padding: "16px", borderRadius: "var(--radius-lg)", background: "var(--surface-subtle)", border: "1px solid var(--border-subtle)" }}>
          <div style={{ font: "var(--weight-medium) var(--text-sm)/1.4 var(--font-core)", marginBottom: "8px" }}>
            {v.rec?.summary}
          </div>
          <div style={{ font: "var(--type-body-sm)", color: "var(--text-secondary)", marginBottom: "12px" }}>
            {v.rec?.nextLabel}
          </div>
          <div style={{ display: "flex", flexWrap: "wrap", gap: "8px" }}>
            {(v.rec?.preview || []).map((p, i0) => (
              <Fragment key={p != null && typeof p === 'object' && (p.id ?? p.key) != null ? String(p.id ?? p.key) + ':' + i0 : i0}>
                <DS.Tag tone={p.tone} size="sm">
                  {p.label}
                </DS.Tag>
              </Fragment>
            ))}
          </div>
          {v.rec?.clampNote ? (
            <div style={{ font: "var(--type-meta)", color: "var(--text-warning)", marginTop: "12px", textWrap: "pretty" }}>
              {v.rec?.clampText}
            </div>
          ) : null}
          <div style={{ font: "var(--type-meta)", color: "var(--text-tertiary)", marginTop: "12px" }}>
            {v.rec?.tzNote}
          </div>
        </div>
        {v.rec?.hasSeries ? (
          <div style={{ display: "flex", flexWrap: "wrap", gap: "8px", paddingTop: "4px" }}>
            <DS.Button variant="secondary" size="sm" iconLeft={v.rec?.pauseIcon} onClick={v.rec?.onPause}>
              {v.rec?.pauseLabel}
            </DS.Button>
            <DS.Button variant="secondary" size="sm" iconLeft="arrow-right" onClick={v.rec?.onSkip}>
              Skip next occurrence
            </DS.Button>
            <DS.Button variant="destructive-subtle" size="sm" iconLeft="x" onClick={v.rec?.onEnd}>
              End series
            </DS.Button>
          </div>
        ) : null}
      </div>
    </DS.Dialog>
    <DS.ToastStack>
      {(v.toasts || []).map((t, i0) => (
        <Fragment key={t != null && typeof t === 'object' && (t.id ?? t.key) != null ? String(t.id ?? t.key) + ':' + i0 : i0}>
          <DS.Toast tone={t.tone} title={t.title} description={t.description} action={t.actionNode} onDismiss={t.onDismiss} />
        </Fragment>
      ))}
    </DS.ToastStack>
    <DS.Dialog open={v.dialog?.open} title={v.dialog?.title} description={v.dialog?.description} tone={v.dialog?.tone} width={v.dialog?.width} footer={v.dialog?.footer} onClose={v.dialog?.onClose}>
      {v.dialog?.hasBody ? (
        <div style={{ display: "flex", flexDirection: "column", gap: "16px" }}>
          {(v.dialog?.fields || []).map((f, i0) => (
            <Fragment key={f != null && typeof f === 'object' && (f.id ?? f.key) != null ? String(f.id ?? f.key) + ':' + i0 : i0}>
              {f.isQr ? (
                <div style={{ display: "flex", justifyContent: "center", padding: "8px 0" }}>
                  <img src={f.src} alt={f.label} width={176} height={176} style={{ display: "block", borderRadius: "6px", border: "1px solid var(--border-subtle)" }} />
                </div>
              ) : null}
              {f.isText ? (
                <DS.Input label={f.label} type={f.inputType} value={f.value} placeholder={f.placeholder} hint={f.hint} error={f.error} onChange={f.onChange} autoComplete={f.autoComplete} />
              ) : null}
              {f.isDate ? (
                <DS.DatePicker value={f.value} today={f.todayISO} onSelect={f.onPick} />
              ) : null}
              {f.isLabels ? <LabelRows rows={f.rows} onName={f.onName} onTone={f.onTone} onRemove={f.onRemove} onRestore={f.onRestore} onAdd={f.onAdd} /> : null}
              {f.isArea ? (
                <DS.Textarea label={f.label} value={f.value} rows={3} placeholder={f.placeholder} hint={f.hint} onChange={f.onChange} />
              ) : null}
              {f.isSelect ? (
                <DS.Select label={f.label} style={{ maxWidth: "none" }} value={f.value} options={f.options} onChange={f.onChange} />
              ) : null}
              {f.isMembers ? (
                <div>
                  <div style={{ font: "var(--type-label)", color: "var(--text-secondary)", marginBottom: "8px" }}>
                    {f.label}
                  </div>
                  <DS.MemberPicker members={f.members} value={f.value} placeholder={f.placeholder} onChange={f.onChange} />
                </div>
              ) : null}
              {f.isPeople ? (
                <div data-cut-lines="" style={{ display: "flex", flexDirection: "column", gap: "20px", maxHeight: "min(calc(100vh - 260px), 460px)", overflowY: "auto", margin: "0 -8px", padding: "0 8px" }}>
                  {f.canInvite ? (
                    <div>
                      <div style={{ font: "var(--type-label)", color: "var(--text-secondary)", marginBottom: "8px" }}>
                        Invite by email
                      </div>
                      <div style={{ display: "flex", gap: "8px", alignItems: "flex-start" }}>
                        <div style={{ flex: "1", minWidth: "0" }}>
                          <DS.Input type="email" value={f.inviteValue} placeholder="name@company.com" onChange={f.onInviteInput} />
                        </div>
                        <DS.Button variant="primary" size="md" onClick={f.onInvite}>
                          Invite
                        </DS.Button>
                      </div>
                      <div style={{ font: "var(--type-meta)", color: "var(--text-tertiary)", marginTop: "8px", textWrap: "pretty" }}>
                        People outside the workspace join as guests and only see this board.
                      </div>
                    </div>
                  ) : null}
                  {(f.groups || []).map((g, i1) => (
                    <Fragment key={g != null && typeof g === 'object' && (g.id ?? g.key) != null ? String(g.id ?? g.key) + ':' + i1 : i1}>
                      <div>
                        <div style={{ display: "flex", alignItems: "baseline", gap: "8px", marginBottom: "8px" }}>
                          <span style={{ font: "var(--type-eyebrow)", letterSpacing: "var(--tracking-caps)", textTransform: "uppercase", color: "var(--text-tertiary)" }}>
                            {g.title}
                          </span>
                          <span style={{ font: "var(--type-meta)", color: "var(--text-tertiary)" }}>
                            {g.count}
                          </span>
                        </div>
                        {g.isEmpty ? (
                          <div style={{ padding: "12px", borderRadius: "6px", border: "1px dashed var(--border-default)", font: "var(--type-body-sm)", color: "var(--text-tertiary)" }}>
                            {g.empty}
                          </div>
                        ) : null}
                        <div style={{ display: "flex", flexDirection: "column", margin: "0 -8px" }}>
                          {(g.rows || []).map((p, i2) => (
                            <Fragment key={p != null && typeof p === 'object' && (p.id ?? p.key) != null ? String(p.id ?? p.key) + ':' + i2 : i2}>
                              <div style={{ display: "flex", alignItems: "center", gap: "12px", minHeight: "44px", padding: "4px 8px", borderRadius: "5px" }} className={"tkhr"}>
                                <DS.Avatar name={p.name} src={p.src} color={p.color} size="sm" />
                                <div style={{ flex: "1", minWidth: "0" }}>
                                  <div style={{ font: "var(--weight-medium) var(--text-sm)/1.3 var(--font-core)", color: "var(--text-primary)", whiteSpace: "nowrap", overflow: "hidden", textOverflow: "ellipsis" }}>
                                    {p.name}
                                  </div>
                                  <div style={{ font: "var(--type-meta)", color: "var(--text-tertiary)", whiteSpace: "nowrap", overflow: "hidden", textOverflow: "ellipsis" }}>
                                    {p.meta}
                                  </div>
                                </div>
                                {p.hasBadge ? (
                                  <DS.Tag tone={p.badgeTone} size="sm">
                                    {p.badge}
                                  </DS.Tag>
                                ) : null}
                                {p.hasAction2 ? (
                                  <DS.Button variant="subtle" size="sm" onClick={p.onAction2}>
                                    {p.action2}
                                  </DS.Button>
                                ) : null}
                                {p.hasAction ? (
                                  <DS.Button variant={p.actionVariant} size="sm" onClick={p.onAction}>
                                    {p.action}
                                  </DS.Button>
                                ) : null}
                              </div>
                            </Fragment>
                          ))}
                        </div>
                      </div>
                    </Fragment>
                  ))}
                </div>
              ) : null}
              {f.isSwitch ? (
                <DS.Switch checked={f.value} label={f.label} description={f.hint} onChange={f.onChange} />
              ) : null}
              {f.isAvatar ? (
                <div style={{ display: "flex", flexDirection: "column", gap: "16px", alignItems: "center" }}>
                  {v.dialog?.av?.hasImage ? (
                    <>
                    <div onPointerDown={v.dialog?.av?.onDown} style={{ position: "relative", width: v.dialog?.av?.stage, height: v.dialog?.av?.stage, borderRadius: "50%", overflow: "hidden", background: "var(--surface-sunken)", border: "1px solid var(--border-subtle)", cursor: "grab", touchAction: "none" }}>
                      {" "}{v.dialog?.av?.imgNode}{" "}
                    </div>
                    <div style={{ display: "flex", alignItems: "center", gap: "12px", width: "100%", maxWidth: "300px" }}>
                      <DS.Icon name="search" size={15} color="var(--text-tertiary)" />
                      <input type="range" min="1" max="3" step="0.02" value={v.dialog?.av?.zoom} onChange={v.dialog?.av?.onZoom} onInput={v.dialog?.av?.onZoom} style={{ flex: "1", minWidth: "0", accentColor: "var(--accent-primary)" }} />
                      <span style={{ font: "var(--type-label-sm)", color: "var(--text-tertiary)", width: "40px", textAlign: "right" }}>
                        {v.dialog?.av?.zoomLabel}
                      </span>
                    </div>
                    <div style={{ display: "flex", flexWrap: "wrap", gap: "8px", justifyContent: "center" }}>
                      <label style={{ display: "inline-flex", alignItems: "center", gap: "8px", height: "32px", padding: "0 12px", borderRadius: "4px", border: "1px solid var(--border-default)", background: "var(--surface-default)", font: "var(--type-label)", color: "var(--text-primary)", cursor: "pointer" }}>
                        <DS.Icon name="upload" size={14} />
                        {" "}Choose another{" "}
                        <input type="file" accept="image/*" onChange={v.dialog?.av?.onFile} style={{ display: "none" }} />
                      </label>
                      <DS.Button variant="subtle" size="sm" onClick={v.dialog?.av?.onRecenter}>
                        Recenter
                      </DS.Button>
                      {v.dialog?.av?.canRemove ? (
                        <DS.Button variant="destructive-subtle" size="sm" iconLeft="trash" onClick={v.dialog?.av?.onRemove}>
                          Remove
                        </DS.Button>
                      ) : null}
                    </div>
                    <span style={{ font: "var(--type-meta)", color: "var(--text-tertiary)" }}>
                      Drag the image to reposition it.
                    </span>
                    </>
                  ) : null}
                  {v.dialog?.av?.empty ? (
                    <label style={{ display: "flex", flexDirection: "column", alignItems: "center", justifyContent: "center", gap: "12px", width: "100%", padding: "32px 20px", borderRadius: "6px", border: "1px dashed var(--border-default)", background: "var(--surface-subtle)", cursor: "pointer", textAlign: "center" }}>
                      <DS.Avatar name={v.dialog?.av?.name} color={v.dialog?.av?.color} size="xl" />
                      <span style={{ font: "var(--weight-medium) var(--text-sm)/1.4 var(--font-core)", color: "var(--text-primary)" }}>
                        Choose an image
                      </span>
                      <span style={{ font: "var(--type-meta)", color: "var(--text-tertiary)" }}>
                        PNG, JPEG, or WebP up to 6 MB. Cropped to a circle.
                      </span>
                      <input type="file" accept="image/*" onChange={v.dialog?.av?.onFile} style={{ display: "none" }} />
                    </label>
                  ) : null}
                </div>
              ) : null}
              {f.isArchive ? (
                <div style={{ display: "flex", flexDirection: "column", gap: "20px" }}>
                  {(f.sections || []).map((sec, i1) => (
                    <Fragment key={sec != null && typeof sec === 'object' && (sec.id ?? sec.key) != null ? String(sec.id ?? sec.key) + ':' + i1 : i1}>
                      <div>
                        <div style={{ display: "flex", alignItems: "baseline", gap: "8px", marginBottom: "8px" }}>
                          <span style={{ font: "var(--type-label)", color: "var(--text-secondary)" }}>
                            {sec.title}
                          </span>
                          <span style={{ font: "var(--type-label-sm)", color: "var(--text-tertiary)" }}>
                            {sec.count}
                          </span>
                        </div>
                        {sec.empty ? (
                          <div style={{ padding: "12px 16px", borderRadius: "6px", background: "var(--surface-muted)", font: "var(--type-body-sm)", color: "var(--text-tertiary)" }}>
                            {sec.emptyText}
                          </div>
                        ) : null}
                        {sec.hasRows ? (
                          <div style={{ display: "flex", flexDirection: "column", maxHeight: "240px", overflowY: "auto", border: "1px solid var(--border-subtle)", borderRadius: "6px" }}>
                            {(sec.rows || []).map((ar, i2) => (
                              <Fragment key={ar != null && typeof ar === 'object' && (ar.id ?? ar.key) != null ? String(ar.id ?? ar.key) + ':' + i2 : i2}>
                                <div style={{ display: "flex", alignItems: "center", gap: "12px", flex: "0 0 auto", padding: "12px 12px", borderTop: ar.border }}>
                                  <span style={{ flex: "1", minWidth: "0" }}>
                                    <span style={{ display: "block", font: "var(--weight-medium) var(--text-sm)/1.3 var(--font-core)", whiteSpace: "nowrap", overflow: "hidden", textOverflow: "ellipsis" }}>
                                      {ar.title}
                                    </span>
                                    <span style={{ display: "block", font: "var(--type-meta)", color: "var(--text-tertiary)", marginTop: "2px" }}>
                                      {ar.meta}
                                    </span>
                                  </span>
                                  <DS.Button variant="secondary" size="sm" iconLeft="arrow-up-right" onClick={ar.onRestore}>
                                    Restore
                                  </DS.Button>
                                </div>
                              </Fragment>
                            ))}
                          </div>
                        ) : null}
                      </div>
                    </Fragment>
                  ))}
                </div>
              ) : null}
              {f.isIcons ? (
                <div>
                  <div style={{ font: "var(--type-label)", color: "var(--text-secondary)", marginBottom: "8px" }}>
                    {f.label}
                  </div>
                  <div style={{ display: "grid", gridTemplateColumns: "repeat(8, minmax(0, 1fr))", gap: "8px" }}>
                    {(f.options || []).map((ic, i1) => (
                      <Fragment key={ic != null && typeof ic === 'object' && (ic.id ?? ic.key) != null ? String(ic.id ?? ic.key) + ':' + i1 : i1}>
                        <button type="button" onClick={ic.onSelect} title={ic.label} aria-label={ic.label} aria-pressed={ic.selected} style={{ display: "inline-flex", alignItems: "center", justifyContent: "center", aspectRatio: "1 / 1", padding: "0", borderRadius: "5px", border: `1.5px solid ${ic.border ?? ''}`, background: ic.bg, color: ic.color, cursor: "pointer", transition: "var(--transition-control)" }} className={"tkhs"}>
                          <DS.Icon name={ic.name} size={18} />
                        </button>
                      </Fragment>
                    ))}
                  </div>
                </div>
              ) : null}
              {f.isBoardLook ? (
                <DS.BoardLookPicker {...f.look} />
              ) : null}
              {f.isNote ? (
                <div style={{ padding: "12px 16px", borderRadius: "var(--radius-lg)", background: "var(--surface-subtle)", border: "1px solid var(--border-subtle)", font: "var(--type-body-sm)", color: "var(--text-secondary)", textWrap: "pretty" }}>
                  {f.label}
                </div>
              ) : null}
            </Fragment>
          ))}
        </div>
      ) : null}
    </DS.Dialog>
    </>
  );
}
