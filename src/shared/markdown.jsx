/* Taskeni Markdown — a small, dependency-free Markdown subset rendered as
   React elements. There is no HTML passthrough and no dangerouslySetInnerHTML:
   every piece of user text reaches the DOM as a React text node or as an
   attribute value React escapes, and link hrefs pass an allowlist
   (http:, https:, mailto:). That makes script injection structurally
   impossible rather than a matter of sanitizer coverage.

   Exports:
     parseMarkdown(src, { mentionNames }?) -> Block[]
     Markdown({ text, resolveTaskKey, mentionNames, onToggleTask, compact })
     stripMarkdown(src) -> string
     toggleTaskInSource(src, lineIndex, checked) -> string
     safeHref(url) -> string | null
*/
import React from 'react';

/* ------------------------------------------------------------------ */
/* URL safety                                                          */
/* ------------------------------------------------------------------ */

const SAFE_PROTOCOLS = new Set(['http:', 'https:', 'mailto:']);

/** Returns the URL if it is an absolute http(s)/mailto URL, else null. */
export function safeHref(url) {
  if (typeof url !== 'string') return null;
  const u = url.trim();
  // Browsers strip tabs/newlines/control chars inside schemes ("java\tscript:"),
  // so any whitespace or control character disqualifies the URL outright.
  if (!u || /[\s\u0000-\u001f\u007f-\u009f]/.test(u)) return null;
  if (!/^(https?:\/\/|mailto:)/i.test(u)) return null;
  try {
    const parsed = new URL(u);
    if (!SAFE_PROTOCOLS.has(parsed.protocol)) return null;
    if (parsed.protocol !== 'mailto:' && !parsed.hostname) return null;
  } catch {
    return null;
  }
  return u;
}

/** Hrefs returned by the app's own resolveTaskKey: allow same-origin paths too. */
function safeInternalHref(url) {
  if (typeof url !== 'string') return null;
  const u = url.trim();
  if (/^\/(?!\/)/.test(u) || u.startsWith('#') || u.startsWith('?')) {
    return /[\s\u0000-\u001f\\]/.test(u) ? null : u;
  }
  return safeHref(u);
}

/* ------------------------------------------------------------------ */
/* Inline parsing                                                      */
/* ------------------------------------------------------------------ */

const PUNCT = /[!-/:-@[-`{-~]/;
const ALNUM = /[A-Za-z0-9]/;
const WORD_U = /[\p{L}\p{N}_]/u;
const SPACE = /\s/;

const EMAIL_RE = /^[A-Za-z0-9][A-Za-z0-9._%+-]*@[A-Za-z0-9](?:[A-Za-z0-9-]*[A-Za-z0-9])?(?:\.[A-Za-z0-9](?:[A-Za-z0-9-]*[A-Za-z0-9])?)+/;
const URL_RE = /^(?:https?:\/\/|www\.)[^\s<>"`]+/i;
const TASK_KEY_RE = /^[A-Z]{2,6}-\d+(?![A-Za-z0-9_])/;

/** Length of a backtick code span starting at i, or 0 if unterminated. */
function codeSpanEnd(s, i) {
  let n = 0;
  while (s[i + n] === '`') n++;
  const fence = '`'.repeat(n);
  let j = i + n;
  while (j < s.length) {
    const k = s.indexOf(fence, j);
    if (k < 0) return -1;
    let m = 0;
    while (s[k + m] === '`') m++;
    if (m === n) return k; // index of the closing run
    j = k + m;
  }
  return -1;
}

/** Find the closing delimiter for emphasis-like spans, skipping code spans and escapes. */
function findCloser(s, from, delim) {
  let j = from;
  while (j < s.length) {
    const c = s[j];
    if (c === '\\') { j += 2; continue; }
    if (c === '`') {
      let n = 0; while (s[j + n] === '`') n++;
      const end = codeSpanEnd(s, j);
      j = end < 0 ? j + n : end + n;
      continue;
    }
    if (delim === '*' && s.startsWith('**', j)) { j += 2; continue; }
    if (s.startsWith(delim, j) && j > from && !SPACE.test(s[j - 1])) {
      if (delim === '_' && j + 1 < s.length && ALNUM.test(s[j + 1])) { j++; continue; }
      return j;
    }
    j++;
  }
  return -1;
}

/** Match a balanced [label] starting at i; returns index of the closing ']' or -1. */
function findLabelEnd(s, i) {
  let depth = 0;
  for (let j = i; j < s.length; j++) {
    const c = s[j];
    if (c === '\\') { j++; continue; }
    if (c === '`') {
      const end = codeSpanEnd(s, j);
      if (end >= 0) { let n = 0; while (s[j + n] === '`') n++; j = end + n - 1; continue; }
    }
    if (c === '[') depth++;
    else if (c === ']') { depth--; if (depth === 0) return j; }
  }
  return -1;
}

/** Parse "(url "title")" at i (s[i] === '('); returns { url, title, end } or null. */
function parseLinkDest(s, i) {
  let j = i + 1;
  while (s[j] === ' ') j++;
  let url = '';
  if (s[j] === '<') {
    const k = s.indexOf('>', j);
    if (k < 0) return null;
    url = s.slice(j + 1, k);
    if (/[<\n]/.test(url)) return null;
    j = k + 1;
  } else {
    let depth = 0;
    const start = j;
    for (; j < s.length; j++) {
      const c = s[j];
      if (c === '\\') { j++; continue; }
      if (c === '(') depth++;
      else if (c === ')') { if (depth === 0) break; depth--; }
      else if (SPACE.test(c)) break;
    }
    url = s.slice(start, j);
  }
  while (s[j] === ' ') j++;
  let title;
  const q = s[j];
  if (q === '"' || q === "'") {
    const k = s.indexOf(q, j + 1);
    if (k < 0) return null;
    title = s.slice(j + 1, k);
    j = k + 1;
    while (s[j] === ' ') j++;
  }
  if (s[j] !== ')') return null;
  return { url: url.replace(/\\([!-/:-@[-`{-~])/g, '$1'), title, end: j + 1 };
}

/** Trim trailing punctuation from a bare URL the way GFM does. */
function trimUrl(url) {
  let u = url;
  for (;;) {
    const last = u[u.length - 1];
    if (/[?!.,:;*_~'"]/.test(last)) { u = u.slice(0, -1); continue; }
    if (last === ')' || last === ']') {
      const open = last === ')' ? '(' : '[';
      const opens = u.split(open).length - 1;
      const closes = u.split(last).length - 1;
      if (closes > opens) { u = u.slice(0, -1); continue; }
    }
    return u;
  }
}

function sortedNames(names) {
  if (!Array.isArray(names)) return [];
  return [...new Set(names.filter((n) => typeof n === 'string' && n.trim()).map((n) => n.trim()))]
    .sort((a, b) => b.length - a.length);
}

/**
 * Parse inline Markdown into nodes.
 * ctx: { names: string[] (sorted longest-first), inLink: boolean }
 */
function parseInline(s, ctx) {
  const out = [];
  let buf = '';
  const flush = () => { if (buf) { out.push({ type: 'text', value: buf }); buf = ''; } };
  const push = (node) => { flush(); out.push(node); };
  const failed = new Set(); // delimiters known to have no closer from here on

  let i = 0;
  while (i < s.length) {
    const c = s[i];
    const prev = i > 0 ? s[i - 1] : '';

    // Backslash escapes
    if (c === '\\' && i + 1 < s.length && PUNCT.test(s[i + 1])) { buf += s[i + 1]; i += 2; continue; }

    // Hard break
    if (c === '\n') { push({ type: 'lineBreak' }); i++; continue; }

    // Code span
    if (c === '`') {
      let n = 0; while (s[i + n] === '`') n++;
      const end = codeSpanEnd(s, i);
      if (end < 0) { buf += s.slice(i, i + n); i += n; continue; }
      let value = s.slice(i + n, end).replace(/\n/g, ' ');
      if (value.length > 2 && value[0] === ' ' && value[value.length - 1] === ' ' && value.trim()) value = value.slice(1, -1);
      push({ type: 'code', value });
      i = end + n;
      continue;
    }

    // Angle autolink <https://…> / <mailto:…> / <user@host>
    if (c === '<' && !ctx.inLink) {
      const m = /^<([^\s<>]+)>/.exec(s.slice(i));
      if (m) {
        const inner = m[1];
        if (/^(https?:\/\/|mailto:)/i.test(inner) && safeHref(inner)) {
          push({ type: 'autolink', href: inner, value: inner.replace(/^mailto:/i, '') });
          i += m[0].length; continue;
        }
        const em = EMAIL_RE.exec(inner);
        if (em && em[0] === inner) {
          push({ type: 'autolink', href: `mailto:${inner}`, value: inner });
          i += m[0].length; continue;
        }
      }
    }

    // Link [label](url)
    if (c === '[' && !ctx.inLink) {
      const close = findLabelEnd(s, i);
      if (close > i && s[close + 1] === '(') {
        const dest = parseLinkDest(s, close + 1);
        if (dest) {
          const children = parseInline(s.slice(i + 1, close), { ...ctx, inLink: true });
          const href = safeHref(dest.url);
          flush();
          if (href) out.push({ type: 'link', href, title: dest.title, children });
          else out.push(...children); // unsafe/relative destination: keep the label as plain text
          i = dest.end;
          continue;
        }
      }
    }

    // Strong / strike
    if ((c === '*' && s[i + 1] === '*') || (c === '~' && s[i + 1] === '~')) {
      const delim = c + c;
      if (!failed.has(delim) && i + 2 < s.length && !SPACE.test(s[i + 2])) {
        const end = findCloser(s, i + 2, delim);
        if (end > i + 2) {
          push({ type: c === '*' ? 'strong' : 'strike', children: parseInline(s.slice(i + 2, end), ctx) });
          i = end + 2;
          continue;
        }
        failed.add(delim);
      }
      buf += delim; i += 2; continue;
    }

    // Emphasis
    if (c === '*' || c === '_') {
      const opener = !failed.has(c) && i + 1 < s.length && !SPACE.test(s[i + 1]) && s[i + 1] !== c
        && !(c === '_' && prev && ALNUM.test(prev));
      if (opener) {
        const end = findCloser(s, i + 1, c);
        if (end > i + 1) {
          push({ type: 'em', children: parseInline(s.slice(i + 1, end), ctx) });
          i = end + 1;
          continue;
        }
        failed.add(c);
      }
      buf += c; i++; continue;
    }

    const boundary = !prev || !ALNUM.test(prev);

    if (!ctx.inLink && boundary) {
      // Bare URL
      if ((c === 'h' || c === 'H' || c === 'w' || c === 'W') && !/[/@.:_-]/.test(prev)) {
        const m = URL_RE.exec(s.slice(i, i + 2048));
        if (m) {
          const raw = trimUrl(m[0]);
          const href = /^www\./i.test(raw) ? `https://${raw}` : raw;
          if ((raw.length > 4 && !/^www\.$/i.test(raw)) && safeHref(href) && (/^www\.[A-Za-z0-9-]/i.test(raw) || /^https?:\/\/[^/?#]/i.test(raw))) {
            push({ type: 'autolink', href, value: raw });
            i += raw.length;
            continue;
          }
        }
      }
      // Email
      if (ALNUM.test(c) && !/[._%+-]/.test(prev)) {
        const m = EMAIL_RE.exec(s.slice(i, i + 512));
        if (m && !/[A-Za-z0-9_@]/.test(s[i + m[0].length] || '')) {
          push({ type: 'autolink', href: `mailto:${m[0]}`, value: m[0] });
          i += m[0].length;
          continue;
        }
      }
    }

    // Task key (TSK-12, ABC-7)
    if (!ctx.inLink && c >= 'A' && c <= 'Z' && (!prev || !/[A-Za-z0-9_-]/.test(prev))) {
      const m = TASK_KEY_RE.exec(s.slice(i, i + 32));
      if (m) { push({ type: 'taskKey', key: m[0] }); i += m[0].length; continue; }
    }

    // Mention
    if (c === '@' && ctx.names.length && (!prev || !/[\p{L}\p{N}_.+-]/u.test(prev))) {
      let hit = null;
      for (const name of ctx.names) {
        const cand = s.slice(i + 1, i + 1 + name.length);
        if (cand.toLowerCase() === name.toLowerCase() && !WORD_U.test(s[i + 1 + name.length] || '')) { hit = { name, cand }; break; }
      }
      if (hit) {
        push({ type: 'mention', name: hit.name, value: `@${hit.cand}` });
        i += 1 + hit.cand.length;
        continue;
      }
    }

    buf += c;
    i++;
  }
  flush();
  return out;
}

/* ------------------------------------------------------------------ */
/* Block parsing                                                       */
/* ------------------------------------------------------------------ */

const FENCE_RE = /^ {0,3}(`{3,}|~{3,})\s*([\w+#.-]*)[^`]*$/;
const HR_RE = /^ {0,3}([-*_])(?:[ \t]*\1){2,}[ \t]*$/;
const HEADING_RE = /^ {0,3}(#{1,6})(?:[ \t]+(.*?))?(?:[ \t]+#+)?[ \t]*$/;
const QUOTE_RE = /^ {0,3}>[ ]?(.*)$/;
const BULLET_RE = /^([ \t]*)([-*+])(?:[ \t]+(.*))?$/;
const ORDERED_RE = /^([ \t]*)(\d{1,9})([.)])(?:[ \t]+(.*))?$/;
const TASK_RE = /^\[([ xX])\](?:[ \t]+(.*))?$/;

const isBlank = (t) => !t.trim();
const indentOf = (ws) => ws.replace(/\t/g, '    ').length;

function listMatch(text) {
  if (HR_RE.test(text)) return null;
  let m = BULLET_RE.exec(text);
  if (m) return { indent: indentOf(m[1]), ordered: false, body: m[3] || '' };
  m = ORDERED_RE.exec(text);
  if (m) return { indent: indentOf(m[1]), ordered: true, start: Number(m[2]), body: m[4] || '' };
  return null;
}

function startsBlock(text) {
  return FENCE_RE.test(text) || HR_RE.test(text) || HEADING_RE.test(text) || QUOTE_RE.test(text) || !!listMatch(text);
}

/** lines: Array<{ text, line }> */
function parseBlocks(lines, ctx) {
  const blocks = [];
  let i = 0;
  while (i < lines.length) {
    const { text } = lines[i];
    if (isBlank(text)) { i++; continue; }

    // Fenced code
    const fence = FENCE_RE.exec(text);
    if (fence) {
      const marker = fence[1];
      const closeRe = new RegExp(`^ {0,3}${marker[0] === '`' ? '`' : '~'}{${marker.length},}\\s*$`);
      const body = [];
      i++;
      while (i < lines.length && !closeRe.test(lines[i].text)) { body.push(lines[i].text); i++; }
      i++; // closing fence (or EOF)
      blocks.push({ type: 'codeBlock', lang: fence[2] || '', value: body.join('\n') });
      continue;
    }

    if (HR_RE.test(text)) { blocks.push({ type: 'hr' }); i++; continue; }

    const h = HEADING_RE.exec(text);
    if (h) {
      blocks.push({ type: 'heading', level: Math.min(h[1].length, 3), children: parseInline((h[2] || '').trim(), ctx) });
      i++;
      continue;
    }

    if (QUOTE_RE.test(text)) {
      const inner = [];
      while (i < lines.length && QUOTE_RE.test(lines[i].text)) {
        inner.push({ text: QUOTE_RE.exec(lines[i].text)[1], line: lines[i].line });
        i++;
      }
      blocks.push({ type: 'blockquote', children: parseBlocks(inner, ctx) });
      continue;
    }

    if (listMatch(text)) {
      i = parseListRegion(lines, i, ctx, blocks);
      continue;
    }

    // Paragraph
    const para = [];
    while (i < lines.length && !isBlank(lines[i].text) && (para.length === 0 || !startsBlock(lines[i].text))) {
      para.push(lines[i].text.trim());
      i++;
    }
    blocks.push({ type: 'paragraph', children: parseInline(para.join('\n'), ctx) });
  }
  return blocks;
}

function parseListRegion(lines, start, ctx, blocks) {
  const items = [];
  let i = start;
  let prevBlank = false;
  while (i < lines.length) {
    const { text, line } = lines[i];
    if (isBlank(text)) {
      // A blank line continues the list only if another item follows.
      let k = i + 1;
      while (k < lines.length && isBlank(lines[k].text)) k++;
      if (k < lines.length && listMatch(lines[k].text)) { i = k; prevBlank = true; continue; }
      break;
    }
    const m = listMatch(text);
    if (m) {
      const task = m.ordered ? null : TASK_RE.exec(m.body);
      items.push({
        indent: m.indent,
        ordered: m.ordered,
        start: m.start,
        checked: task ? task[1] !== ' ' : null,
        body: task ? (task[2] || '') : m.body,
        line,
      });
      prevBlank = false;
      i++;
      continue;
    }
    const indented = /^( {2,}|\t)/.test(text);
    if (items.length && (indented || (!prevBlank && !startsBlock(text)))) {
      items[items.length - 1].body += `\n${text.trim()}`;
      i++;
      continue;
    }
    break;
  }

  // Build a tree from indentation.
  const stack = []; // { indent, list }
  const mkList = (it) => (it.ordered
    ? { type: 'orderedList', start: it.start, items: [] }
    : { type: 'bulletList', items: [] });
  for (const it of items) {
    const item = { type: 'listItem', checked: it.checked, line: it.line, children: parseInline(it.body, ctx), lists: [] };
    while (stack.length > 1 && it.indent < stack[stack.length - 1].indent) stack.pop();
    let top = stack[stack.length - 1];
    if (top && it.indent > top.indent + 1 && top.list.items.length) {
      const nested = mkList(it);
      top.list.items[top.list.items.length - 1].lists.push(nested);
      stack.push({ indent: it.indent, list: nested });
      top = stack[stack.length - 1];
    } else if (!top || (stack.length === 1 && top.list.type !== (it.ordered ? 'orderedList' : 'bulletList'))) {
      const list = mkList(it);
      blocks.push(list);
      stack.length = 0;
      stack.push({ indent: it.indent, list });
      top = stack[0];
    }
    top.list.items.push(item);
  }
  for (const b of blocks) if (b.type === 'bulletList') b.task = b.items.some((x) => x.checked !== null);
  return i;
}

/**
 * Parse Markdown source into a block AST.
 * @param {string} src
 * @param {{ mentionNames?: string[] }} [options]
 */
export function parseMarkdown(src, options = {}) {
  const text = typeof src === 'string' ? src : src == null ? '' : String(src);
  const lines = text.replace(/\r\n?/g, '\n').split('\n').map((t, line) => ({ text: t, line }));
  return parseBlocks(lines, { names: sortedNames(options.mentionNames), inLink: false });
}

/** Rewrite the task checkbox on a given 0-based source line. */
export function toggleTaskInSource(src, lineIndex, checked) {
  const lines = String(src ?? '').split(/\r\n|\r|\n/);
  const l = lines[lineIndex];
  if (l == null) return src;
  lines[lineIndex] = l.replace(/^(\s*(?:>\s?)*\s*[-*+][ \t]+)\[[ xX]\]/, `$1[${checked ? 'x' : ' '}]`);
  return lines.join('\n');
}

/* ------------------------------------------------------------------ */
/* Plain text                                                          */
/* ------------------------------------------------------------------ */

function inlineText(nodes) {
  let s = '';
  for (const n of nodes) {
    switch (n.type) {
      case 'text': case 'code': s += n.value; break;
      case 'autolink': case 'mention': s += n.value; break;
      case 'taskKey': s += n.key; break;
      case 'lineBreak': s += '\n'; break;
      default: s += inlineText(n.children || []);
    }
  }
  return s;
}

function blocksText(blocks) {
  const parts = [];
  for (const b of blocks) {
    switch (b.type) {
      case 'paragraph': case 'heading': parts.push(inlineText(b.children)); break;
      case 'codeBlock': parts.push(b.value); break;
      case 'blockquote': parts.push(blocksText(b.children)); break;
      case 'bulletList': case 'orderedList':
        parts.push(b.items.map((it) => [inlineText(it.children), ...it.lists.map((l) => blocksText([l]))].filter(Boolean).join('\n')).join('\n'));
        break;
      default: break;
    }
  }
  return parts.filter((p) => p !== '').join('\n');
}

/** Markdown -> plain text for previews, notifications and search. */
export function stripMarkdown(src) {
  return blocksText(parseMarkdown(src)).replace(/[ \t]+\n/g, '\n').replace(/\n{3,}/g, '\n\n').trim();
}

/* ------------------------------------------------------------------ */
/* Rendering                                                           */
/* ------------------------------------------------------------------ */

const S = {
  root: { font: 'var(--type-body-sm)', color: 'var(--text-primary)', overflowWrap: 'anywhere', minWidth: 0 },
  p: { margin: 0 },
  h1: { margin: 0, fontFamily: 'var(--font-core)', fontSize: '18px', fontWeight: 500, lineHeight: 'var(--leading-snug)', color: 'var(--text-primary)' },
  h2: { margin: 0, fontFamily: 'var(--font-core)', fontSize: '16px', fontWeight: 500, lineHeight: 'var(--leading-snug)', color: 'var(--text-primary)' },
  h3: { margin: 0, fontFamily: 'var(--font-core)', fontSize: 'var(--text-md)', fontWeight: 600, lineHeight: 'var(--leading-snug)', color: 'var(--text-primary)' },
  list: { margin: 0, paddingLeft: 'var(--space-9)' },
  taskList: { margin: 0, paddingLeft: 0, listStyle: 'none' },
  li: { marginTop: 'var(--space-1)' },
  taskLi: { marginTop: 'var(--space-1)', display: 'flex', alignItems: 'flex-start', gap: 'var(--space-3)', listStyle: 'none' },
  checkbox: { margin: '3px 0 0', flexShrink: 0, accentColor: 'var(--accent-primary)' },
  taskDone: { color: 'var(--text-secondary)', textDecoration: 'line-through' },
  quote: { margin: 0, paddingLeft: 'var(--space-5)', borderLeft: '2px solid var(--border-subtle)', color: 'var(--text-secondary)' },
  pre: { margin: 0, padding: 'var(--space-4) var(--space-5)', background: 'var(--surface-muted)', border: '1px solid var(--border-subtle)', borderRadius: 'var(--radius-sm)', overflowX: 'auto', fontFamily: 'var(--font-mono)', fontSize: 'var(--text-xs)', lineHeight: 'var(--leading-normal)', whiteSpace: 'pre' },
  preCode: { fontFamily: 'inherit', fontSize: 'inherit' },
  code: { padding: '1px var(--space-2)', background: 'var(--surface-muted)', borderRadius: 'var(--radius-sm)', fontFamily: 'var(--font-mono)', fontSize: '0.92em' },
  hr: { margin: 0, border: 'none', borderTop: '1px solid var(--border-subtle)' },
  link: { color: 'var(--text-link)', textDecoration: 'underline', textUnderlineOffset: '2px' },
  taskKey: { color: 'var(--text-link)', textDecoration: 'none', fontWeight: 500 },
  mention: { padding: '0 var(--space-1)', borderRadius: 'var(--radius-sm)', background: 'var(--surface-accent-subtle)', color: 'var(--text-accent)', fontWeight: 500 },
  strong: { fontWeight: 600 },
};

const EXTERNAL = { target: '_blank', rel: 'noopener noreferrer nofollow' };

function renderInline(nodes, opts, keyPrefix = '') {
  return nodes.map((n, idx) => {
    const key = `${keyPrefix}${idx}`;
    switch (n.type) {
      case 'text': return <React.Fragment key={key}>{n.value}</React.Fragment>;
      case 'lineBreak': return <br key={key} />;
      case 'code': return <code key={key} style={S.code}>{n.value}</code>;
      case 'strong': return <strong key={key} style={S.strong}>{renderInline(n.children, opts, `${key}.`)}</strong>;
      case 'em': return <em key={key}>{renderInline(n.children, opts, `${key}.`)}</em>;
      case 'strike': return <del key={key}>{renderInline(n.children, opts, `${key}.`)}</del>;
      case 'link': {
        const href = safeHref(n.href);
        if (!href) return <React.Fragment key={key}>{renderInline(n.children, opts, `${key}.`)}</React.Fragment>;
        return <a key={key} href={href} title={n.title || undefined} style={S.link} {...EXTERNAL}>{renderInline(n.children, opts, `${key}.`)}</a>;
      }
      case 'autolink': {
        const href = safeHref(n.href);
        if (!href) return <React.Fragment key={key}>{n.value}</React.Fragment>;
        return <a key={key} href={href} style={S.link} {...EXTERNAL}>{n.value}</a>;
      }
      case 'taskKey': {
        let res = null;
        try { res = opts.resolveTaskKey ? opts.resolveTaskKey(n.key) : null; } catch { res = null; }
        const href = res ? safeInternalHref(res.href) : null;
        if (!href) return <React.Fragment key={key}>{n.key}</React.Fragment>;
        const external = /^(https?:|mailto:)/i.test(href);
        return (
          <a key={key} href={href} title={typeof res.title === 'string' ? res.title : undefined} style={S.taskKey} data-task-key={n.key} {...(external ? EXTERNAL : {})}>
            {n.key}
          </a>
        );
      }
      case 'mention': return <span key={key} className="tk-mention" style={S.mention}>{n.value}</span>;
      default: return null;
    }
  });
}

function renderList(list, opts, key, depth) {
  const isTask = list.type === 'bulletList' && list.task;
  const Tag = list.type === 'orderedList' ? 'ol' : 'ul';
  const style = isTask ? S.taskList : S.list;
  const extra = list.type === 'orderedList' && list.start !== 1 ? { start: list.start } : {};
  return (
    <Tag key={key} style={style} {...extra}>
      {list.items.map((it, idx) => {
        const nested = it.lists.map((l, j) => renderList(l, opts, `${key}.${idx}.${j}`, depth + 1));
        const content = renderInline(it.children, opts, `${key}.${idx}.`);
        if (it.checked === null) {
          return <li key={idx} style={isTask ? { ...S.li, marginLeft: 'var(--space-9)' } : S.li}>{content}{nested}</li>;
        }
        const interactive = typeof opts.onToggleTask === 'function';
        return (
          <li key={idx} style={S.taskLi} data-task-line={it.line}>
            <input
              type="checkbox"
              checked={it.checked}
              disabled={!interactive}
              readOnly={!interactive}
              onChange={interactive ? () => opts.onToggleTask(it.line, !it.checked) : undefined}
              aria-label={it.checked ? 'Mark item incomplete' : 'Mark item complete'}
              style={{ ...S.checkbox, cursor: interactive ? 'pointer' : 'default' }}
            />
            <div style={{ minWidth: 0, flex: 1 }}>
              <span style={it.checked ? S.taskDone : undefined}>{content}</span>
              {nested}
            </div>
          </li>
        );
      })}
    </Tag>
  );
}

function renderBlocks(blocks, opts, keyPrefix = '') {
  const gap = opts.compact ? 'var(--space-2)' : 'var(--space-4)';
  return blocks.map((b, idx) => {
    const key = `${keyPrefix}${idx}`;
    let el;
    switch (b.type) {
      case 'paragraph': el = <p key={key} style={S.p}>{renderInline(b.children, opts, `${key}.`)}</p>; break;
      case 'heading': {
        const Tag = `h${b.level}`;
        el = <Tag key={key} style={S[`h${b.level}`]}>{renderInline(b.children, opts, `${key}.`)}</Tag>;
        break;
      }
      case 'bulletList': case 'orderedList': el = renderList(b, opts, key, 0); break;
      case 'blockquote': el = <blockquote key={key} style={S.quote}>{renderBlocks(b.children, opts, `${key}.`)}</blockquote>; break;
      case 'codeBlock': {
        const lang = /^[\w+#.-]{1,32}$/.test(b.lang) ? b.lang : '';
        el = (
          <pre key={key} style={S.pre}>
            <code style={S.preCode} className={lang ? `language-${lang}` : undefined} data-lang={lang || undefined}>{b.value}</code>
          </pre>
        );
        break;
      }
      case 'hr': el = <hr key={key} style={S.hr} />; break;
      default: return null;
    }
    if (idx === 0) return el;
    return React.cloneElement(el, { style: { ...el.props.style, marginTop: gap } });
  });
}

/**
 * Render Markdown text as React elements.
 * @param {{
 *   text: string,
 *   resolveTaskKey?: (key: string) => ({ href: string, title?: string } | null),
 *   mentionNames?: string[],
 *   onToggleTask?: (lineIndex: number, checked: boolean) => void,
 *   compact?: boolean,
 * }} props
 */
export function Markdown({ text, resolveTaskKey, mentionNames, onToggleTask, compact = false }) {
  const blocks = parseMarkdown(text, { mentionNames });
  if (!blocks.length) return null;
  const opts = { resolveTaskKey, onToggleTask, compact };
  return <div className="tk-markdown" style={S.root}>{renderBlocks(blocks, opts)}</div>;
}

export default Markdown;
