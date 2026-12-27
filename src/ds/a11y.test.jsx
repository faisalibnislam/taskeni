/* What a keyboard or a screen reader gets from the shared components (the 2026-12-27 UI pass). */
import React from 'react';
import { describe, expect, test } from 'vitest';
import { renderToStaticMarkup as html } from 'react-dom/server';
import { AvatarGroup } from './people/AvatarGroup.jsx';
import { DataTable } from './data/DataTable.jsx';
import { TaskListRow } from './data/TaskListRow.jsx';
import { DatePicker } from './forms/DatePicker.jsx';
import { Switch } from './forms/Switch.jsx';
import { Tag } from './metadata/Tag.jsx';
import { ProgressBar } from './task/ProgressBar.jsx';

describe('names and roles', () => {
  test('a member’s id and job title never become HTML attributes', () => {
    const out = html(<AvatarGroup members={[{ id: 'u1', name: 'Diego Morales', role: 'Mobile engineer', color: 'teal' }]} />);
    expect(out).toContain('title="Diego Morales"');
    expect(out).not.toMatch(/role=|id=/);
  });

  test('progress bars, switches, rows and tags say what they are for', () => {
    expect(html(<ProgressBar value={3} max={4} ariaLabel="Subtasks done" />)).toContain('aria-label="Subtasks done"');
    expect(html(<ProgressBar value={3} max={4} />)).toContain('aria-label="Progress"');
    expect(html(<Switch checked onChange={() => {}} ariaLabel="Mentions" />)).toContain('aria-label="Mentions"');
    expect(html(<TaskListRow title="Fix CSV export" onToggle={() => {}} />)).toContain('aria-label="Mark complete: Fix CSV export"');
    expect(html(<Tag onRemove={() => {}}>Due this week</Tag>)).toMatch(/<button type="button" aria-label="Remove Due this week"/);
  });
});

describe('structure', () => {
  test('a sortable header holds a button and says how it is sorted', () => {
    const out = html(<DataTable columns={[{ key: 'a', label: 'Title', sortable: true }, { key: 'b', label: 'List' }]} rows={[{ id: 1, a: 'x', b: 'y' }]} sort={{ key: 'a', dir: 'asc' }} />);
    expect(out).toMatch(/<th aria-sort="ascending"[^>]*><button type="button"/);
    expect(out.match(/<button/g)).toHaveLength(1);
  });

  test('the date picker’s days sit in week rows and read as dates', () => {
    const out = html(<DatePicker value="2026-12-01" today="2026-12-27" />);
    expect(out.match(/role="row"/g)).toHaveLength(6);
    expect(out.match(/role="gridcell"/g)).toHaveLength(42);
    expect(out).toContain('aria-label="Tue, Dec 1, 2026"');
    expect(out).toContain('aria-label="Sun, Dec 27, 2026, today"');
  });
});
