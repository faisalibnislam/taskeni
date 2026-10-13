Right-edge panel. The default home for task detail.

```jsx
<Drawer open={open} onClose={close} subtitle="TSK-214" title="Rework the onboarding empty state">
  <EditableDescription value={desc} />
</Drawer>
```

`inline` drops the scrim and border radius so it can sit inside a board layout.
