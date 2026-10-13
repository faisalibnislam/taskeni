Standard action button — use `primary` for the single most important action in a view, `secondary` for everything else.

```jsx
<Button variant="primary" iconLeft="plus" onClick={createTask}>New task</Button>
<Button variant="secondary" size="sm">Filter</Button>
<Button variant="destructive" loading>Deleting…</Button>
```

Variants: `primary` (watermelon fill, white text), `secondary` (white, hairline border, soft shadow), `subtle` (no chrome until hover), `destructive` (red fill), `destructive-subtle` (red on tinted red). Sizes `sm` 28px / `md` 36px / `lg` 44px. `loading` swaps the left icon for a Spinner and disables the button.
