Floating translucent bar pinned near the bottom of a mobile screen. Active item is a dark rounded square.

```jsx
<MobileNav active="home" onSelect={go} items={[
  {id:'home',label:'Home',icon:'house'},
  {id:'board',label:'Board',icon:'columns-3'},
  {id:'inbox',label:'Inbox',icon:'inbox',badge:true},
]} />
```

Position it yourself: `position:fixed; left:50%; transform:translateX(-50%); bottom:14px`. It relies on backdrop blur, so keep real content scrolling underneath.
