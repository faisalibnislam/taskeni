Month-grid day cell plus its two children. Cap at three events and pass the rest to `overflow`.

```jsx
<CalendarCell day={18} today events={[
  {title:'Ship auth patch', tone:'melon', time:'10a'},
  {title:'Design review', tone:'blue'},
]} overflow={2} />
```
