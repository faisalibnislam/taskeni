The only way to render an icon in Taskeni. Geometry is Lucide (ISC), inlined so there is no runtime fetch.

```jsx
<Icon name="calendar" size={16} />
<Icon name="triangle-alert" size={18} color="var(--state-danger)" title="Overdue" />
```

Sizes come from `--icon-*` (12/14/16/18/20/24). Stroke stays 1.5. `ICON_NAMES` lists everything available; never hand-roll an SVG instead of adding to the set.
