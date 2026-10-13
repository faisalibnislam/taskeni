Month grid for setting a due date. Drop it inside a `Popover` anchored to a `DueDateBadge`.

```jsx
<Popover trigger={<DueDateBadge date="Oct 3" status="soon" />}>
  <DatePicker year={2026} month={9} selected={3} today={16} onSelect={setDue} />
</Popover>
```
