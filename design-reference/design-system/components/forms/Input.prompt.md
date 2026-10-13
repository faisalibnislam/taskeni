Single-line text field. Hairline border, white fill, watermelon focus ring.

```jsx
<Input label="Task name" placeholder="What needs doing?" />
<Input label="Estimate" suffix="hrs" defaultValue="4" />
<Input label="Board URL" error="That name is already taken" />
```

Pass `error` for the red border + FieldMessage, `hint` for neutral helper text. Never use both.
