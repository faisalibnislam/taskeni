@mention autocomplete. Filters `people` by `query`; position it yourself against the caret.

```jsx
<MentionSuggest query="da" people={team} activeIndex={0} onPick={insert} />
```
