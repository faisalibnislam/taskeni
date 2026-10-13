The board's atomic unit. Padding is deliberately tight so a column shows five or six cards without scrolling.

```jsx
<TaskCard id="TSK-214" title="Rework the onboarding empty state"
  labels={[{label:'Design',tone:'blue'}]} priority="high"
  due="Sep 18" dueStatus="soon" comments={4} checklist="3/5"
  assignees={[{name:'Priya Raman',color:'leaf'}]} />
```

`dragging` adds the lift shadow and a slight rotation. Don't add fields — if a card needs more, it needs the detail drawer.
