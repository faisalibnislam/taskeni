Centered modal for confirmations and short forms.

```jsx
<Dialog open={open} onClose={close} tone="danger"
  title="Delete this task?" description="This removes it from the board for everyone."
  footer={<><Button variant="subtle" onClick={close}>Cancel</Button>
           <Button variant="destructive">Delete task</Button></>} />
```
