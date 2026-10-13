Quiet table for the table view and reports. Hairline rules, no zebra striping.

```jsx
<DataTable columns={cols} rows={tasks} sort={sort} onSort={setSort}
  empty={<EmptyState icon="table-2" title="Nothing matches those filters" />} />
```
