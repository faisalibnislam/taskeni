import React from 'react';
import { describe, expect, test, vi } from 'vitest';
import { renderToStaticMarkup } from 'react-dom/server';
import { Markdown, parseMarkdown, stripMarkdown, toggleTaskInSource, safeHref } from './markdown.jsx';

const html = (text, props = {}) => renderToStaticMarkup(<Markdown text={text} {...props} />);
const inl = (text, opts) => parseMarkdown(text, opts)[0].children;

describe('blocks', () => {
  test('paragraphs split on blank lines; single newlines become <br>', () => {
    const out = html('one\ntwo\n\nthree');
    expect(out).toContain('<p style="margin:0">one<br/>two</p>');
    expect(out.match(/<p /g)).toHaveLength(2);
    expect(parseMarkdown('one\ntwo\n\nthree').map((b) => b.type)).toEqual(['paragraph', 'paragraph']);
  });

  test('headings 1-3 with modest sizes; 4+ clamp to h3; #tag is not a heading', () => {
    const ast = parseMarkdown('# A\n## B\n### C\n#### D\n#tag');
    expect(ast.slice(0, 4).map((b) => b.level)).toEqual([1, 2, 3, 3]);
    expect(ast[4].type).toBe('paragraph');
    const out = html('# Big\n\n## Mid\n\n### Small');
    expect(out).toMatch(/<h1 style="[^"]*font-size:18px;font-weight:500/);
    expect(out).toMatch(/<h2 style="[^"]*font-size:16px;font-weight:500/);
    expect(out).toMatch(/<h3 style="[^"]*font-size:var\(--text-md\);font-weight:600/);
  });

  test('bullet list', () => {
    const ast = parseMarkdown('- a\n* b\n+ c');
    expect(ast).toHaveLength(1);
    expect(ast[0].type).toBe('bulletList');
    expect(ast[0].items).toHaveLength(3);
    expect(html('- a\n- b')).toMatch(/<ul[^>]*><li[^>]*>a<\/li><li[^>]*>b<\/li><\/ul>/);
  });

  test('ordered list keeps its start number', () => {
    const ast = parseMarkdown('3. x\n4. y');
    expect(ast[0]).toMatchObject({ type: 'orderedList', start: 3 });
    expect(html('3. x\n4. y')).toContain('<ol style="margin:0;padding-left:var(--space-9)" start="3">');
    expect(html('1. x')).not.toContain('start=');
  });

  test('nested lists by indentation', () => {
    const ast = parseMarkdown('- a\n  - a1\n  - a2\n- b');
    expect(ast).toHaveLength(1);
    expect(ast[0].items).toHaveLength(2);
    expect(ast[0].items[0].lists[0].items).toHaveLength(2);
    expect(html('- a\n  - a1')).toMatch(/<li[^>]*>a<ul[^>]*><li[^>]*>a1<\/li><\/ul><\/li>/);
  });

  test('list item continuation lines join into the item', () => {
    const ast = parseMarkdown('- first\n  more');
    expect(ast[0].items[0].children).toEqual([{ type: 'text', value: 'first' }, { type: 'lineBreak' }, { type: 'text', value: 'more' }]);
  });

  test('task list items carry checked state and source line', () => {
    const ast = parseMarkdown('Intro\n\n- [ ] todo\n- [x] done\n- plain');
    const list = ast[1];
    expect(list.task).toBe(true);
    expect(list.items.map((i) => [i.checked, i.line])).toEqual([[false, 2], [true, 3], [null, 4]]);
  });

  test('task checkboxes are disabled without onToggleTask', () => {
    const out = html('- [ ] a\n- [X] b');
    expect(out.match(/type="checkbox"/g)).toHaveLength(2);
    expect(out.match(/disabled=""/g)).toHaveLength(2);
    expect(out).toMatch(/checked=""/);
  });

  test('task checkboxes are interactive with onToggleTask and report line + new state', () => {
    const onToggleTask = vi.fn();
    const out = html('- [ ] a', { onToggleTask });
    expect(out).not.toContain('disabled');
    // Drive the onChange handler through the element tree.
    const tree = Markdown({ text: 'x\n- [ ] a\n- [x] b', onToggleTask });
    const lists = tree.props.children.filter((c) => c && c.type === 'ul');
    const items = lists[0].props.children;
    items[0].props.children[0].props.onChange();
    items[1].props.children[0].props.onChange();
    expect(onToggleTask).toHaveBeenNthCalledWith(1, 1, true);
    expect(onToggleTask).toHaveBeenNthCalledWith(2, 2, false);
  });

  test('toggleTaskInSource rewrites only the targeted checkbox', () => {
    const src = '- [ ] a\n- [x] b\n- c';
    expect(toggleTaskInSource(src, 0, true)).toBe('- [x] a\n- [x] b\n- c');
    expect(toggleTaskInSource(src, 1, false)).toBe('- [ ] a\n- [ ] b\n- c');
    expect(toggleTaskInSource(src, 2, true)).toBe(src);
  });

  test('blockquote parses nested blocks', () => {
    const ast = parseMarkdown('> quoted **bold**\n> - item');
    expect(ast[0].type).toBe('blockquote');
    expect(ast[0].children.map((b) => b.type)).toEqual(['paragraph', 'bulletList']);
    expect(html('> hi')).toMatch(/<blockquote style="[^"]*border-left:2px solid var\(--border-subtle\)[^"]*"><p[^>]*>hi<\/p><\/blockquote>/);
  });

  test('fenced code block with language keeps content literal', () => {
    const src = '```js\nconst a = **b** < c;\n\n// [x](javascript:1)\n```';
    const ast = parseMarkdown(src);
    expect(ast).toEqual([{ type: 'codeBlock', lang: 'js', value: 'const a = **b** < c;\n\n// [x](javascript:1)' }]);
    const out = html(src);
    expect(out).toContain('class="language-js"');
    expect(out).toContain('const a = **b** &lt; c;');
    expect(out).not.toContain('<a ');
    expect(out).not.toContain('<strong');
  });

  test('unterminated fence runs to end of input', () => {
    expect(parseMarkdown('```\nopen')).toEqual([{ type: 'codeBlock', lang: '', value: 'open' }]);
  });

  test('horizontal rules', () => {
    expect(parseMarkdown('---\n* * *\n___').map((b) => b.type)).toEqual(['hr', 'hr', 'hr']);
    expect(html('a\n\n---\n\nb')).toContain('<hr style=');
  });

  test('blocks after the first get a margin; compact tightens it', () => {
    expect(html('a\n\nb')).toContain('margin-top:var(--space-4)');
    expect(html('a\n\nb', { compact: true })).toContain('margin-top:var(--space-2)');
  });

  test('empty input renders nothing', () => {
    expect(html('')).toBe('');
    expect(html(undefined)).toBe('');
    expect(parseMarkdown('\n\n  \n')).toEqual([]);
  });
});

describe('inlines', () => {
  test('strong, em (* and _), strike, code', () => {
    expect(inl('**b** *i* _u_ ~~s~~ `c`').map((n) => n.type)).toEqual(['strong', 'text', 'em', 'text', 'em', 'text', 'strike', 'text', 'code']);
    const out = html('**b** *i* _u_ ~~s~~ `c`');
    expect(out).toContain('<strong style="font-weight:600">b</strong>');
    expect(out).toContain('<em>i</em>');
    expect(out).toContain('<em>u</em>');
    expect(out).toContain('<del>s</del>');
    expect(out).toMatch(/<code style="[^"]*">c<\/code>/);
  });

  test('nested emphasis', () => {
    expect(html('**bold *and italic***')).toBeTruthy();
    expect(html('*a **b** c*')).toContain('<em>a <strong style="font-weight:600">b</strong> c</em>');
  });

  test('intraword underscores and unmatched delimiters stay literal', () => {
    expect(stripMarkdown('snake_case_name')).toBe('snake_case_name');
    expect(inl('snake_case_name')).toEqual([{ type: 'text', value: 'snake_case_name' }]);
    expect(inl('2 * 3 * 4')).toEqual([{ type: 'text', value: '2 * 3 * 4' }]);
    expect(inl('**open')).toEqual([{ type: 'text', value: '**open' }]);
  });

  test('code containing ** stays literal, and ** around code works', () => {
    expect(inl('`a **b** c`')).toEqual([{ type: 'code', value: 'a **b** c' }]);
    expect(inl('**x `y**` z**')[0]).toEqual({ type: 'strong', children: [{ type: 'text', value: 'x ' }, { type: 'code', value: 'y**' }, { type: 'text', value: ' z' }] });
  });

  test('backslash escapes', () => {
    expect(inl('\\*not em\\*')).toEqual([{ type: 'text', value: '*not em*' }]);
  });

  test('link with bold inside the label', () => {
    const out = html('see [**docs** here](https://example.com/a?b=1&c=2 "Docs")');
    expect(out).toContain('<a href="https://example.com/a?b=1&amp;c=2" title="Docs" style="');
    expect(out).toContain('target="_blank" rel="noopener noreferrer nofollow"><strong style="font-weight:600">docs</strong> here</a>');
  });

  test('mailto links allowed; relative links render as plain label text', () => {
    expect(html('[mail](mailto:a@b.co)')).toContain('href="mailto:a@b.co"');
    const rel = html('[doc](/settings)');
    expect(rel).not.toContain('<a');
    expect(rel).toContain('>doc</p>');
  });

  test('links with parentheses in the URL', () => {
    expect(inl('[w](https://en.wikipedia.org/wiki/Foo_(bar))')[0].href).toBe('https://en.wikipedia.org/wiki/Foo_(bar)');
  });
});

describe('autolinks', () => {
  const auto = (text) => inl(text).filter((n) => n.type === 'autolink').map((n) => [n.value, n.href]);

  test('bare http/https URLs', () => {
    expect(auto('go to https://example.com/path?q=1 now')).toEqual([['https://example.com/path?q=1', 'https://example.com/path?q=1']]);
    expect(html('http://x.io')).toContain('<a href="http://x.io" style="color:var(--text-link);text-decoration:underline;text-underline-offset:2px" target="_blank" rel="noopener noreferrer nofollow">http://x.io</a>');
  });

  test('www. links get https://', () => {
    expect(auto('visit www.example.com.')).toEqual([['www.example.com', 'https://www.example.com']]);
  });

  test('trailing punctuation is trimmed', () => {
    expect(auto('See https://a.com/x.')).toEqual([['https://a.com/x', 'https://a.com/x']]);
    expect(auto('(see https://a.com/x)')).toEqual([['https://a.com/x', 'https://a.com/x']]);
    expect(auto('https://a.com/x, and https://b.com!')).toEqual([['https://a.com/x', 'https://a.com/x'], ['https://b.com', 'https://b.com']]);
    expect(auto('https://en.wikipedia.org/wiki/Foo_(bar).')).toEqual([['https://en.wikipedia.org/wiki/Foo_(bar)', 'https://en.wikipedia.org/wiki/Foo_(bar)']]);
    const textAfter = inl('(https://a.com)');
    expect(textAfter[textAfter.length - 1]).toEqual({ type: 'text', value: ')' });
  });

  test('emails autolink to mailto:', () => {
    expect(auto('mail jane.doe+tk@example.co.uk.')).toEqual([['jane.doe+tk@example.co.uk', 'mailto:jane.doe+tk@example.co.uk']]);
  });

  test('angle-bracket autolinks', () => {
    expect(auto('<https://a.com/x>')).toEqual([['https://a.com/x', 'https://a.com/x']]);
  });

  test('no autolinking inside code or mid-word', () => {
    expect(auto('`https://a.com`')).toEqual([]);
    expect(auto('xhttps://a.com')).toEqual([]);
    expect(auto('https://')).toEqual([]);
  });
});

describe('task keys and mentions', () => {
  const resolveTaskKey = (key) => (key === 'TSK-12' ? { href: '/t/TSK-12', title: 'Fix the login bug' } : null);

  test('resolved task key renders an internal link with a title tooltip', () => {
    const out = html('Blocked by TSK-12.', { resolveTaskKey });
    expect(out).toContain('<a href="/t/TSK-12" title="Fix the login bug"');
    expect(out).toContain('data-task-key="TSK-12">TSK-12</a>');
    expect(out).not.toContain('target="_blank"');
  });

  test('unresolved or unresolvable task keys stay plain text', () => {
    expect(html('see TSK-99', { resolveTaskKey })).toBe(html('see TSK-99'));
    expect(html('see TSK-99')).not.toContain('<a');
    expect(inl('AB-1 ABCDEF-2 ABCDEFG-3 aTSK-4 TSK-5x').filter((n) => n.type === 'taskKey').map((n) => n.key)).toEqual(['AB-1', 'ABCDEF-2']);
  });

  test('resolveTaskKey hrefs are still sanitized', () => {
    const out = html('TSK-1', { resolveTaskKey: () => ({ href: 'javascript:alert(1)', title: 'x' }) });
    expect(out).not.toContain('<a');
    expect(html('TSK-1', { resolveTaskKey: () => ({ href: '//evil.com', title: 'x' }) })).not.toContain('<a');
  });

  test('task keys inside a link label do not nest anchors', () => {
    const out = html('[TSK-12 notes](https://a.com)', { resolveTaskKey });
    expect(out.match(/<a /g)).toHaveLength(1);
  });

  test('mentions highlight only known names (case-insensitive, longest match)', () => {
    const mentionNames = ['Ana', 'Ana Lima', 'Bo'];
    const out = html('hi @ana and @Ana Lima and @Bob and @Zed', { mentionNames });
    expect(out).toContain('<span class="tk-mention"');
    expect(out).toContain('>@ana</span>');
    expect(out).toContain('>@Ana Lima</span>');
    expect(out).not.toContain('>@Bo</span>');
    expect(out).toContain('@Bob');
    expect(out).toContain('@Zed');
    expect(html('@Ana', {})).not.toContain('tk-mention');
  });

  test('emails are not mistaken for mentions', () => {
    const out = html('ana@ana.com', { mentionNames: ['ana'] });
    expect(out).not.toContain('tk-mention');
    expect(out).toContain('href="mailto:ana@ana.com"');
  });
});

describe('stripMarkdown', () => {
  test('removes syntax and keeps text', () => {
    const src = '# Title\n\nSome **bold** and [a link](https://x.com) `code`.\n\n- [x] done\n- todo\n\n> quote\n\n---\n\n```\nraw *x*\n```';
    expect(stripMarkdown(src)).toBe('Title\nSome bold and a link code.\ndone\ntodo\nquote\nraw *x*');
  });

  test('handles empty and non-string input', () => {
    expect(stripMarkdown('')).toBe('');
    expect(stripMarkdown(null)).toBe('');
  });
});

describe('XSS', () => {
  const ALLOWED_TAGS = new Set(['div', 'p', 'br', 'h1', 'h2', 'h3', 'ul', 'ol', 'li', 'input', 'blockquote', 'pre', 'code', 'hr', 'strong', 'em', 'del', 'a', 'span']);
  // Inspect only real tags; escaped text such as "&lt;img onerror=…" is inert.
  const noExec = (out) => {
    const tags = out.match(/<\/?[a-zA-Z][^>]*>/g) || [];
    for (const tag of tags) {
      const name = /^<\/?([a-zA-Z0-9]+)/.exec(tag)[1].toLowerCase();
      expect(ALLOWED_TAGS.has(name), tag).toBe(true);
      expect(tag).not.toMatch(/\son[a-z]+=/i);
      expect(tag).not.toMatch(/\s(src|srcdoc|formaction)=/i);
      const href = /\shref="([^"]*)"/.exec(tag);
      if (href) expect(href[1]).toMatch(/^(https?:\/\/|mailto:|\/[^/])/i);
    }
  };

  test('javascript: links render as plain label text', () => {
    const out = html('[click](javascript:alert(1))');
    noExec(out);
    expect(out).not.toContain('<a');
    expect(out).toContain('click');
  });

  test('mixed-case and obfuscated javascript: schemes', () => {
    for (const src of [
      '[x](JaVaScRiPt:alert(1))',
      '[x]( javascript:alert(1))',
      '[x](<javascript:alert(1)>)',
      '[x](java\tscript:alert(1))',
      '[x](&#106;avascript:alert(1))',
      '[x](javascript&colon;alert(1))',
      '<javascript:alert(1)>',
    ]) {
      const out = html(src);
      noExec(out);
      expect(out).not.toContain('<a');
    }
  });

  test('data: and vbscript: URLs are refused', () => {
    for (const src of ['[x](data:text/html;base64,PHNjcmlwdD5hbGVydCgxKTwvc2NyaXB0Pg==)', '[x](vbscript:msgbox(1))', 'data:text/html,<script>alert(1)</script>']) {
      const out = html(src);
      noExec(out);
      expect(out).not.toContain('<a');
    }
  });

  test('raw <script> renders escaped', () => {
    const out = html('<script>alert(1)</script>');
    noExec(out);
    expect(out).toContain('&lt;script&gt;alert(1)&lt;/script&gt;');
  });

  test('<img onerror> renders escaped', () => {
    const out = html('hello <img src=x onerror="alert(1)"> world');
    expect(out).not.toMatch(/<img/i);
    expect(out).toContain('&lt;img src=x onerror=&quot;alert(1)&quot;&gt;');
  });

  test('HTML entities are shown literally, not decoded into markup', () => {
    const out = html('&lt;script&gt;alert(1)&lt;/script&gt; &#60;b&#62;');
    noExec(out);
    expect(out).toContain('&amp;lt;script&amp;gt;');
    expect(out).toContain('&amp;#60;b&amp;#62;');
  });

  test('quotes in URLs cannot break out of the href attribute', () => {
    const out = html('[x](https://a.com/"onmouseover="alert(1))');
    noExec(out);
    const out2 = html('https://a.com/?q="><script>alert(1)</script>');
    noExec(out2);
    expect(out2).toContain('&lt;script&gt;');
  });

  test('markdown inside code is not interpreted', () => {
    const out = html('`[x](javascript:alert(1)) <script>` and\n```\n<img src=x onerror=alert(1)>\n```');
    noExec(out);
    expect(out).toContain('[x](javascript:alert(1)) &lt;script&gt;');
    expect(out).toContain('&lt;img src=x onerror=alert(1)&gt;');
  });

  test('code block language cannot inject attributes', () => {
    const out = html('```js" onclick="alert(1)\nx\n```');
    noExec(out);
  });

  test('mention names and task titles are escaped', () => {
    const out = html('@<b>x</b> TSK-1', {
      mentionNames: ['<b>x</b>'],
      resolveTaskKey: () => ({ href: '/t/1', title: '"><script>alert(1)</script>' }),
    });
    noExec(out);
    expect(out).toContain('&lt;b&gt;x&lt;/b&gt;');
    expect(out).toContain('title="&quot;&gt;&lt;script&gt;');
  });

  test('safeHref allowlist', () => {
    expect(safeHref('https://a.com')).toBe('https://a.com');
    expect(safeHref('HTTP://A.COM')).toBe('HTTP://A.COM');
    expect(safeHref('mailto:x@y.z')).toBe('mailto:x@y.z');
    for (const bad of ['javascript:alert(1)', 'data:text/html,x', 'vbscript:x', '/rel', '//evil.com', 'https://', 'ftp://a.com', 'https://a.com/\nx', '', null]) {
      expect(safeHref(bad)).toBeNull();
    }
  });

  test('component output never uses dangerouslySetInnerHTML', () => {
    const walk = (el) => {
      if (!el || typeof el !== 'object') return;
      if (Array.isArray(el)) { el.forEach(walk); return; }
      expect(el.props?.dangerouslySetInnerHTML).toBeUndefined();
      walk(el.props?.children);
    };
    walk(Markdown({ text: '# h\n\n**b** [l](https://a.com) <script>\n\n- [ ] t\n\n> q\n\n```\nc\n```', mentionNames: ['A'] }));
  });
});
