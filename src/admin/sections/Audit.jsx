/* Admin → Audit log: every change made from the admin panel, newest first. */
import { usePaginatedQuery } from 'convex/react';
import { api } from '../../../convex/_generated/api';
import { DS } from '@/ds';
import { Card, Page, Pill, Table, fmtDateTime } from '../ui';

const AREA_TONE = { user: 'blue', workspace: 'lavender', catalog: 'amber', polar: 'amber', billing: 'amber', support: 'green', flags: 'red', announcement: 'green' };

export default function Audit() {
  const { results, status, loadMore } = usePaginatedQuery(api.admin.core.auditLog, {}, { initialNumItems: 50 });
  return (
    <Page title="Audit log" subtitle="Every change made from the admin panel: who, what and when. Entries can’t be edited or removed.">
      <Card padded={false}>
        <Table
          loading={status === 'LoadingFirstPage'}
          empty="No admin actions yet."
          columns={[
            { key: 'at', label: 'When', width: 180, render: (r) => <span style={{ whiteSpace: 'nowrap' }}>{fmtDateTime(r.at)}</span> },
            { key: 'admin', label: 'Admin', render: (r) => r.adminEmail },
            { key: 'action', label: 'Action', render: (r) => <Pill tone={AREA_TONE[r.action.split('.')[0]] || 'gray'}>{r.action}</Pill> },
            { key: 'target', label: 'Target', render: (r) => <code style={{ font: 'var(--type-mono)', fontSize: 12 }}>{r.target || '—'}</code> },
            { key: 'detail', label: 'Detail', render: (r) => r.detail || '—' },
          ]}
          rows={results.map((r) => ({ ...r, _key: r._id }))}
        />
        {status === 'CanLoadMore' ? (
          <div style={{ padding: 12, display: 'flex', justifyContent: 'center' }}>
            <DS.Button variant="secondary" size="sm" onClick={() => loadMore(50)}>Load more</DS.Button>
          </div>
        ) : null}
      </Card>
    </Page>
  );
}
