import React from 'react';
import { Icon } from '../icon/Icon.jsx';

/** Quiet data table. Hairline row rules, no zebra striping, sticky-capable header. `footer` (values by column key) adds a totals row. */
export function DataTable({ columns = [], rows = [], sort, onSort, onRowClick, selectable = false, selected = [], empty, footer, style = {} }) {
  const [hoverRow, setHoverRow] = React.useState(null);
  return (
    <div style={{
      background: 'var(--surface-default)', border: '1px solid var(--border-subtle)',
      borderRadius: 'var(--radius-2xl)', overflow: 'hidden', boxShadow: 'var(--shadow-xs)', ...style,
    }}>
      <table style={{ width: '100%', borderCollapse: 'collapse' }}>
        <thead>
          <tr>
            {columns.map((c) => (
              <th
                key={c.key}
                aria-sort={c.sortable && sort && sort.key === c.key ? (sort.dir === 'asc' ? 'ascending' : 'descending') : undefined}
                onClick={() => c.sortable && onSort && onSort(c.key)}
                style={{
                  padding: '12px 16px', textAlign: c.align || 'left',
                  width: c.width, whiteSpace: 'nowrap',
                  borderBottom: '1px solid var(--border-subtle)',
                  background: 'var(--surface-subtle)',
                  font: 'var(--type-label)', color: 'var(--text-tertiary)',
                  cursor: c.sortable ? 'pointer' : 'default', userSelect: 'none',
                }}
              >
                {/* A button inside, so the keyboard can sort too; its click reaches the header cell's. */}
                {React.createElement(c.sortable ? 'button' : 'span', {
                  ...(c.sortable ? { type: 'button', className: 'tk-quiet' } : null),
                  style: { display: 'inline-flex', alignItems: 'center', gap: 4, ...(c.sortable ? { padding: 0, border: 'none', background: 'none', font: 'inherit', letterSpacing: 'inherit', color: 'inherit', cursor: 'pointer' } : null) },
                }, (<>
                  {c.label}
                  {c.sortable ? <Icon name={sort && sort.key === c.key && sort.dir === 'asc' ? 'chevron-up' : 'chevron-down'} size={13} color={sort && sort.key === c.key ? 'var(--text-primary)' : 'var(--sage-400)'} /> : null}
                </>))}
              </th>
            ))}
          </tr>
        </thead>
        <tbody>
          {rows.length === 0 ? (
            <tr><td colSpan={columns.length} style={{ padding: 0 }}>{empty}</td></tr>
          ) : rows.map((r, ri) => {
            const isSel = selectable && selected.includes(r.id);
            return (
              <tr
                data-row-id={r.id}
                key={r.id || ri}
                onClick={() => onRowClick && onRowClick(r)}
                onMouseEnter={() => setHoverRow(ri)}
                onMouseLeave={() => setHoverRow(null)}
                style={{
                  background: isSel ? 'var(--surface-accent-subtle)' : hoverRow === ri ? 'var(--surface-hover)' : 'transparent',
                  cursor: onRowClick ? 'pointer' : 'default',
                  transition: 'background-color var(--duration-fast) var(--ease-standard)',
                }}
              >
                {columns.map((c) => (
                  <td key={c.key} style={{
                    padding: '0 16px', height: 'var(--tk-row-h, 44px)', textAlign: c.align || 'left', whiteSpace: c.nowrap ? 'nowrap' : undefined,
                    borderBottom: ri === rows.length - 1 ? 'none' : '1px solid var(--border-subtle)',
                    font: 'var(--type-body-sm)', color: 'var(--text-primary)', verticalAlign: 'middle',
                  }}>
                    {c.render ? c.render(r) : r[c.key]}
                  </td>
                ))}
              </tr>
            );
          })}
        </tbody>
        {footer && rows.length ? (
          <tfoot>
            <tr>
              {columns.map((c) => (
                <td key={c.key} style={{
                  padding: '12px 16px', textAlign: c.align || 'left', whiteSpace: 'nowrap',
                  borderTop: '1px solid var(--border-subtle)', background: 'var(--surface-subtle)',
                  font: 'var(--type-label)', color: 'var(--text-secondary)', fontVariantNumeric: 'tabular-nums',
                }}>
                  {footer[c.key] ?? ''}
                </td>
              ))}
            </tr>
          </tfoot>
        ) : null}
      </table>
    </div>
  );
}
