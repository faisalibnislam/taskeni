Sunken well holding TaskCards. Header actions appear on hover only.

```jsx
<BoardColumn title="In progress" count={4} limit={6} accent="var(--data-2)" onAdd={add}>
  {tasks.map(t => <TaskCard key={t.id} {...t} />)}
</BoardColumn>
```
