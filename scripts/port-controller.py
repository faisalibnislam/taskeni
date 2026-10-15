#!/usr/bin/env python3
"""One-time port of the design prototype's controller (scripts/port/controller.raw.js)
into src/app-view/controller.jsx.

The prototype's class is kept nearly verbatim; methods that touched browser storage,
the fake demo clock, or local-only accounts are replaced with versions that talk to Convex.
Replacements live in scripts/controller-overrides/*.js, one file per method, named after it.
A file containing only `// remove` deletes the method.
"""
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
RAW = os.path.join(ROOT, 'scripts/port/controller.raw.js')
OUT = os.path.join(ROOT, 'src/app-view/controller.jsx')
OVR = os.path.join(ROOT, 'scripts/controller-overrides')

src = open(RAW).read()
lines = src.split('\n')

# Locate top-level class members: lines with exactly two-space indentation that start a method.
member_re = re.compile(r'^  (?:async |get |static )?([A-Za-z_$][\w$]*)\s*\(.*\)\s*\{')
starts = []
for i, ln in enumerate(lines):
    m = member_re.match(ln)
    if m:
        starts.append((i, m.group(1)))

def method_span(idx):
    """[start, end) line span of the member starting at starts[idx], including its leading comment block."""
    start, _ = starts[idx]
    # include preceding comment lines that belong to this member
    s = start
    while s > 0 and (lines[s - 1].startswith('  /*') or lines[s - 1].startswith('     ') and lines[s - 2].startswith('  /*')):
        s -= 1
    # end: brace matching from the member line
    depth = 0
    i = start
    in_str = None
    while i < len(lines):
        ln = lines[i]
        j = 0
        while j < len(ln):
            ch = ln[j]
            if in_str:
                if ch == '\\':
                    j += 2
                    continue
                if ch == in_str:
                    in_str = None
            else:
                if ch in '\'"`':
                    in_str = ch
                elif ch == '/' and j + 1 < len(ln) and ln[j + 1] == '/':
                    break
                elif ch == '{':
                    depth += 1
                elif ch == '}':
                    depth -= 1
                    if depth == 0:
                        return start, i + 1
            j += 1
        # template literals may span lines; plain strings may not
        if in_str in ('\'', '"'):
            in_str = None
        i += 1
    raise SystemExit('unbalanced method at line %d' % (start + 1))

overrides = {}
if os.path.isdir(OVR):
    for fn in sorted(os.listdir(OVR)):
        if fn.endswith('.js'):
            overrides[fn[:-3]] = open(os.path.join(OVR, fn)).read().rstrip('\n')

spans = {}
for k, (start, name) in enumerate(starts):
    if name in overrides:
        spans[name] = method_span(k)

missing = set(overrides) - set(spans) - {'__new__'}
# Overrides for methods that don't exist yet are appended as new members.
out = []
i = 0
by_start = {s: (name, e) for name, (s, e) in spans.items()}
while i < len(lines):
    if i in by_start:
        name, e = by_start[i]
        body = overrides[name]
        if body.strip() != '// remove':
            out.append('\n'.join('  ' + l if l else l for l in body.split('\n')))
        i = e
        continue
    out.append(lines[i])
    i += 1

text = '\n'.join(out)
new_members = [overrides[n] for n in sorted(missing)]
if new_members:
    idx = text.rstrip().rfind('}')
    addition = '\n\n'.join('\n'.join('  ' + l if l else l for l in m.split('\n')) for m in new_members)
    text = text[:idx].rstrip('\n') + '\n\n  /* ───────── added for the Convex-backed app ───────── */\n' + addition + '\n}\n'

# Whole-file substitutions.
subs = [
    ('class Component extends DCLogic {', 'export default class TaskeniApp extends React.Component {'),
    ("const NS = window.TaskeniDesignSystem_32148e || {};", 'const NS = DS;'),
    ("const NS = typeof window !== 'undefined' && window.TaskeniDesignSystem_32148e;", 'const NS = DS;'),
]
subs += [
    # Uploads keep their File in this._uploads.
    ("const f = (this._pending || {})[a.id]; if (f) this.readInto(t, a, f);", "const f = (this._uploads[a.id] || {}).file; if (f) this.readInto(t, a, f);"),
    # Email is the sign-in identity, so it isn't edited from the profile form.
    ("""        const email = (ui.setEmail != null ? ui.setEmail : me.email).trim();
        if (email !== me.email) {
          const acct = S.accounts.find((a) => a.userId === me.id);
          if (acct) acct.email = email;
          me.email = email;
        }
""", ""),
    ("onEmail: (e) => this.setUI({ setEmail: e.target.value }),", "onEmail: () => {},"),
    # Password changes run on the server.
    ("""          onConfirm: () => {
            const u = this.state.ui; const acct = (S.accounts || []).find((x) => x.userId === me.id);
            if (!/^(?=.*[a-z])(?=.*\\d).{8,}$/i.test(u.pwNew || '')) { this.pushToast({ tone: 'error', title: 'Use 8 or more characters, with a letter and a number' }); return; }
            if (u.pwNew !== u.pwNew2) { this.pushToast({ tone: 'error', title: "The new passwords don't match" }); return; }
            if (!acct) return;
            this.T.verifyPassword(u.pwCur || '', acct.pw).then((ok) => {
              if (!ok) { this.pushToast({ tone: 'error', title: "Current password doesn't match" }); return; }
              return this.T.hashPassword(u.pwNew).then((h) => {
                acct.pw = h; acct.sessionsRevokedAt = Date.now(); S.session.startedAt = Date.now() + 1;
                this.closeDialog(); this.touch();
                this.pushToast({ tone: 'success', title: 'Password updated', description: 'Other devices were signed out.' });
              });
            });
          },""", "          onConfirm: () => this.changePassword(),"),
    ("onConfirm: () => { acctMe.sessionsRevokedAt = Date.now(); this.signOut(); } }),", "onConfirm: () => this.signOutEverywhere() }),"),
    ("onDecline: () => { i.status = 'revoked'; this.touch(); this.pushToast({ title: 'Invitation declined' }); },", "onDecline: () => this.declineInvitation(i),"),
    ("deleteDisabled: myRole !== 'owner' || Object.keys(S.workspaces).length < 2,", "deleteDisabled: myRole !== 'owner' || Object.values(S.workspaces).filter((w) => !w.invitedOnly).length < 2,"),
    ("const left = Object.keys(S.workspaces);", "const left = Object.values(S.workspaces).filter((w) => !w.invitedOnly).map((w) => w.id);"),
    ("else { this.resetDemo(); return; }", "else { return; }"),
    ("onReset: () => this.confirmReset(),\n      meName", "onReset: () => {},\n      meName"),
    ("onDay: () => this.advanceDemo(1),", "onDay: () => {},"),
    ("onWeek: () => this.advanceDemo(7),", "onWeek: () => {},"),
    ("        onReset: () => this.confirmReset(),\n      };", "        onReset: () => {},\n      };"),
    ("{ value: storeKb, unit: 'KB', label: 'Saved state' },", "{ value: Object.values(S.series).length, unit: 'active', label: 'Recurring schedules' },"),
]
subs += [
    # Occurrences are generated by the server when a series is saved (and hourly).
    ("      this.T.runScheduler(this.S);\n", ""),
    ("    this.T.runScheduler(this.S);\n", ""),
    ("        if (!series.paused) this.T.runScheduler(this.S);\n", ""),
    # No email verification until an email provider is chosen.
    ("needsVerify: !!((S.accounts || []).find((x) => x.userId === me.id && x.verified === false)),", "needsVerify: false,"),
]
subs += [
    ("isAvatar: f.type === 'avatar', isIcons:", "isAvatar: f.type === 'avatar', isQr: f.type === 'qr', src: f.src || '', isIcons:"),
]
subs += [
    ("src: 'assets/taskeni-mark.svg'", "src: '/brand/taskeni-mark.svg'"),
]
subs += [
    # Prototype bug: the Tabs component keys on `value`, so these tabs never switched.
    ("        { id: 'overview', label: 'Overview' },\n        { id: 'activity', label: 'Activity',", "        { value: 'overview', label: 'Overview' },\n        { value: 'activity', label: 'Activity',"),
    ("        { id: 'files', label: 'Files',", "        { value: 'files', label: 'Files',"),
]
subs += [
    # Calendar pills: overdue reads as danger, due today as the signature yellow.
    ("    if (t.dueDate && t.dueDate < this.S.demoDate) return 'orange';", "    if (t.dueDate && t.dueDate < this.S.demoDate) return 'danger';"),
    ("    if (t.dueDate === this.S.demoDate) return 'orange';", "    if (t.dueDate === this.S.demoDate) return 'amber';"),
]
subs += [
    ("        wsInitial: (ws.name || 'T').slice(0, 1).toUpperCase(),", "        wsInitial: (ws.name || 'T').slice(0, 1).toUpperCase(), wsName: ws.name || '',"),
]
subs += [
    # Comment left behind by the removed settleHistory().
    ("  /* A team that has been running its recurring work: occurrences dated before the demo\n     date are already complete, so only the current one is still open. */\n", ""),
]
subs += [("  /* ───────── demo controls ───────── */\n", "")]
subs += [
    # The archived view's empty state points back to active boards instead of repeating "New board".
    ("        emptyAction: dq ? this.el('Button', { variant: 'secondary', onClick: () => this.setUI({ boardsQ: '' }) }, 'Clear search') : this.el('Button', { variant: 'primary', iconLeft: 'plus', onClick: () => this.openNewBoard() }, 'New board'),",
     "        emptyAction: dq ? this.el('Button', { variant: 'secondary', onClick: () => this.setUI({ boardsQ: '' }) }, 'Clear search') : filter === 'archived' ? this.el('Button', { variant: 'secondary', onClick: () => this.setUI({ boardsFilter: 'active' }) }, 'Show active boards') : this.el('Button', { variant: 'primary', iconLeft: 'plus', onClick: () => this.openNewBoard() }, 'New board'),"),
]
subs += [
    ("label, value: f.value, placeholder: f.placeholder || '', hint: f.hint || '',", "label, value: f.value, placeholder: f.placeholder || '', hint: f.hint || '', autoComplete: f.autoComplete,"),
    ("const pf = (k, label, ph) => ({ type: 'text', inputType: 'password', label, placeholder: ph,", "const pf = (k, label, ph) => ({ type: 'text', inputType: 'password', autoComplete: k === 'pwCur' ? 'current-password' : 'new-password', label, placeholder: ph,"),
]
subs += [
    # Settings: two more tabs for the platform features (rendered by features/settings).
    ("{ value: 'notifications', label: 'Notifications' }, { value: 'data', label: 'Data' }],", "{ value: 'notifications', label: 'Notifications' }, { value: 'data', label: 'Data' }, { value: 'integrations', label: 'Integrations' }, { value: 'developers', label: 'API & AI agents' }],"),
    ("subtitle: 'Your profile, workspaces, notifications, and data.',", "subtitle: 'Your profile, workspaces, notifications, data, and connected apps.',"),
    # Email verification is real now: the banner shows until the link in the email is used.
    ("        needsVerify: false,\n", "        needsVerify: !!(S.accounts[0] && S.accounts[0].verified === false) && !this.state.verifySent,\n"),
    ("        onResendVerify: () => { const ac = S.accounts.find((x) => x.userId === me.id); if (!ac) return; ac.verifyToken = T.randomToken(); T.queueEmail(S, ac.email, 'verify', 'Confirm your email for Taskeni', new URL(encodeURI('Taskeni Auth.dc.html') + '?verify=' + ac.verifyToken, location.href).href); this.touch(); this.pushToast({ tone: 'success', title: 'Confirmation link sent', description: 'Sent to ' + ac.email + '.' }); },",
     "        onResendVerify: () => this.resendVerification(),"),
]
subs += [
    # Board → Calendar view (calVM existed in the design but was never rendered).
    ("      viewBoard: ['list', 'table', 'timeline'].indexOf(r.view) < 0, viewList: r.view === 'list', viewTable: r.view === 'table', viewTimeline: r.view === 'timeline', viewCalendar: false,",
     "      viewBoard: ['list', 'table', 'timeline', 'calendar'].indexOf(r.view) < 0, viewList: r.view === 'list', viewTable: r.view === 'table', viewTimeline: r.view === 'timeline', viewCalendar: r.view === 'calendar',\n      cal: r.view === 'calendar' ? this.calVM() : null,"),
    ("      viewValue: ['list', 'table', 'timeline'].indexOf(r.view) >= 0 ? r.view : 'board',\n      viewOptions: [{ value: 'board', label: 'Board' }, { value: 'list', label: 'List' }, { value: 'table', label: 'Table' }, { value: 'timeline', label: 'Timeline' }],",
     "      viewValue: ['list', 'table', 'timeline', 'calendar'].indexOf(r.view) >= 0 ? r.view : 'board',\n      viewOptions: [{ value: 'board', label: 'Board' }, { value: 'list', label: 'List' }, { value: 'table', label: 'Table' }, { value: 'calendar', label: 'Calendar' }, { value: 'timeline', label: 'Timeline' }],"),
    # Board menu: automations, intake form, email address, CSV.
    ("        { separator: true },\n        { label: 'Add list', icon: 'plus', onSelect: () => this.setUI({ addingList: true, newListName: '' }) },",
     "        ...(T.roleOf(S, S.session.userId) !== 'guest' ? [{ label: 'Share with clients', icon: 'share-2', onSelect: () => this._fx && this._fx.open('share', { boardId: b.id }) }] : []),\n        { label: 'Automations', icon: 'zap', onSelect: () => this._fx && this._fx.open('automations', { boardId: b.id }) },\n        { label: 'Request form', icon: 'file-text', onSelect: () => this._fx && this._fx.open('form', { boardId: b.id }) },\n        { label: 'Email to this board', icon: 'mail', onSelect: () => this._fx && this._fx.open('inbox', { boardId: b.id }) },\n        { label: 'Export CSV', icon: 'download', onSelect: () => this.exportCsv() },\n        { label: 'Import CSV', icon: 'upload', onSelect: () => this.importCsv(b.id) },\n        { separator: true },\n        { label: 'Add list', icon: 'plus', onSelect: () => this.setUI({ addingList: true, newListName: '' }) },"),
]
subs += [
    # Members → invitations: whether the invitation email went out.
    ("        expiry: i.status === 'pending' ? 'Expires ' + T.fmtLong(T.toISO(new Date(i.expiresAt))) : i.status === 'expired' ? 'Expired ' + T.fmtLong(T.toISO(new Date(i.expiresAt))) : 'Sent ' + T.fmtLong(T.toISO(new Date(i.sentAt))),",
     "        expiry: (i.status === 'pending' ? 'Expires ' + T.fmtLong(T.toISO(new Date(i.expiresAt))) : i.status === 'expired' ? 'Expired ' + T.fmtLong(T.toISO(new Date(i.expiresAt))) : 'Sent ' + T.fmtLong(T.toISO(new Date(i.sentAt)))) + (i.status !== 'pending' ? '' : i.emailStatus === 'failed' ? ' · email not delivered' + (i.emailError ? ' (' + i.emailError + ')' : '') : i.emailStatus === 'sent' ? ' · email sent' : i.emailStatus === 'queued' ? ' · sending email…' : ''),"),
]
subs += [
    # Reports (sidebar, route, mobile "More"), and Ask Taskeni from the top bar's sparkle button.
    ("            { id: 'activity', label: 'Team activity', icon: 'message-square' },\n",
     "            { id: 'activity', label: 'Team activity', icon: 'message-square' },\n            { id: 'reports', label: 'Reports', icon: 'chart-column' },\n"),
    ("        members: r.name === 'members', settings: r.name === 'settings',",
     "        members: r.name === 'members', settings: r.name === 'settings', reports: r.name === 'reports',"),
    ("        onQuickAdd: () => this.openQuickAdd(),",
     "        onQuickAdd: () => this.openQuickAdd(),\n        onAssistant: () => this._fx && this._fx.open('assistant'),"),
    ("              { label: 'Search', variant: 'primary', onClick: () => { this.closeDialog(); this.go('/search'); } },",
     "              { label: 'Reports', variant: 'secondary', onClick: () => { this.closeDialog(); this.go('/reports'); } },\n              { label: 'Search', variant: 'primary', onClick: () => { this.closeDialog(); this.go('/search'); } },"),
    ("label: 'Members, settings, and search live here on small screens.' }", "label: 'Members, reports, settings, and search live here on small screens.' }"),
]
for a, b in subs:
    if a not in text:
        print('warning: substitution target not found:', a[:60], file=sys.stderr)
    text = text.replace(a, b)

# Named palette instead of scattered hex literals (see PALETTE in the header).
PAL = {'#1B1A14':'ink','#5A5847':'inkSoft','#FFFFFF':'white','#EEECDD':'muted','#AEAC96':'stone','#FBE77C':'yellow','#AED8DC':'blue',
       '#BEDC8C':'green','#F2AE9F':'coral','#D2CBEA':'lavender','#C68577':'coralInk','#92A96B':'greenInk','#7AB5BA':'blueInk','#7A6400':'yellowInk'}
# Lines that hand colors to a non-CSS consumer (the QR encoder) keep their hex literals, since
# some PALETTE entries are CSS variables.
HEX_ONLY = ('toDataURL(',)
text = '\n'.join(l if any(k in l for k in HEX_ONLY) else re.sub(r"'(#[0-9A-Fa-f]{6})'", lambda m: 'PALETTE.' + PAL[m.group(1).upper()] if m.group(1).upper() in PAL else m.group(0), l)
                 for l in text.split('\n'))
# Colors on fills that flip in the dark theme: ink-on-accent text, and the overdue timeline bar
# (a light coral under cream text in dark, so it takes the deep red tint there).
for a, b in [
    ("background: 'var(--accent-primary)', color: '#fff',", "background: 'var(--accent-primary)', color: 'var(--text-inverse)',"),
    ("overdue ? PALETTE.coral : 'var(--tk-hero)',", "overdue ? 'light-dark(' + PALETTE.coral + ', var(--red-100))' : 'var(--tk-hero)',"),
]:
    if a not in text:
        print('warning: palette substitution target not found:', a[:60], file=sys.stderr)
    text = text.replace(a, b)

header = open(os.path.join(OVR, '__header__.txt')).read() if os.path.exists(os.path.join(OVR, '__header__.txt')) else ''
open(OUT, 'w').write(header + text.lstrip('\n'))
print('ported controller:', len(spans), 'methods replaced,', len(missing), 'added')
