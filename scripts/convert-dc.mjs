#!/usr/bin/env node
/*
 * Converts a Claude Design "x-dc" template (the markup half of a *.dc.html file) into JSX.
 *
 *   node scripts/convert-dc.mjs <input.dc.html> <outDir> [--prefix Name]
 *
 * Template → JSX rules
 *   {{ a.b }}                  → {v.a.b}            (v = the controller's renderVals() result)
 *   <sc-if value="{{ x }}">    → {v.x ? <>…</> : null}
 *   <sc-for list="{{ xs }}" as="it">  → {(v.xs || []).map((it, i) => <Fragment key=…>…</Fragment>)}
 *   <x-import component-from-global-scope="NS.Button" icon-left="plus"> → <DS.Button iconLeft="plus">
 *   dc-props="{{ x }}"         → {...v.x}
 *   style="a: b; c: {{ d }}"   → style={{ a: 'b', c: v.d }}
 *   style-hover / style-focus  → generated class with a :hover / :focus rule (written to hover.css)
 *
 * Root-level sections and every `scr.*` screen are written to their own component file.
 */
import fs from 'node:fs';
import path from 'node:path';

const [, , input, outDir, ...rest] = process.argv;
const prefixIdx = rest.indexOf('--prefix');
const PREFIX = prefixIdx >= 0 ? rest[prefixIdx + 1] : '';
const cssOutIdx = rest.indexOf('--css');
const CSS_OUT = cssOutIdx >= 0 ? rest[cssOutIdx + 1] : null;
if (!input || !outDir) {
  console.error('usage: convert-dc.mjs <input.dc.html> <outDir> [--prefix Name] [--css file]');
  process.exit(1);
}

const html = fs.readFileSync(input, 'utf8');
const start = html.indexOf('<x-dc>');
const end = html.indexOf('</x-dc>');
let tpl = html.slice(start + '<x-dc>'.length, end);
tpl = tpl.replace(/<helmet>[\s\S]*?<\/helmet>/, '');

/* ───────── tokenizer ───────── */
const VOID = new Set(['img', 'input', 'br', 'hr', 'meta', 'link', 'source', 'col', 'area', 'wbr']);
function parse(src) {
  const root = { type: 'root', children: [] };
  const stack = [root];
  let i = 0;
  while (i < src.length) {
    if (src.startsWith('<!--', i)) { const j = src.indexOf('-->', i); i = j + 3; continue; }
    if (src[i] === '<' && src[i + 1] === '/') {
      const j = src.indexOf('>', i);
      const name = src.slice(i + 2, j).trim();
      // pop to matching
      let k = stack.length - 1;
      while (k > 0 && stack[k].name !== name) k--;
      if (k === 0) throw new Error('Unmatched close tag </' + name + '> at ' + lineOf(i));
      stack.length = k;
      i = j + 1;
      continue;
    }
    if (src[i] === '<' && /[a-zA-Z]/.test(src[i + 1])) {
      // read tag
      let j = i + 1;
      while (j < src.length && /[a-zA-Z0-9-]/.test(src[j])) j++;
      const name = src.slice(i + 1, j);
      const attrs = [];
      let selfClose = false;
      for (;;) {
        while (/\s/.test(src[j])) j++;
        if (src[j] === '/' && src[j + 1] === '>') { selfClose = true; j += 2; break; }
        if (src[j] === '>') { j++; break; }
        let k = j;
        while (k < src.length && !/[\s=>]/.test(src[k]) && !(src[k] === '/' && src[k + 1] === '>')) k++;
        const an = src.slice(j, k);
        j = k;
        while (/\s/.test(src[j])) j++;
        let av = null;
        if (src[j] === '=') {
          j++;
          while (/\s/.test(src[j])) j++;
          const q = src[j];
          if (q === '"' || q === "'") {
            const e2 = src.indexOf(q, j + 1);
            av = src.slice(j + 1, e2);
            j = e2 + 1;
          } else {
            let e2 = j;
            while (e2 < src.length && !/[\s>]/.test(src[e2])) e2++;
            av = src.slice(j, e2);
            j = e2;
          }
        }
        attrs.push([an, av]);
      }
      const node = { type: 'el', name, attrs, children: [], line: lineOf(i) };
      stack[stack.length - 1].children.push(node);
      if (!selfClose && !VOID.has(name.toLowerCase())) stack.push(node);
      i = j;
      continue;
    }
    // text
    let j = src.indexOf('<', i + 1);
    if (j < 0) j = src.length;
    // guard: a '<' that is not a tag start
    while (j < src.length && !(src[j + 1] === '/' || /[a-zA-Z!]/.test(src[j + 1]))) { j = src.indexOf('<', j + 1); if (j < 0) { j = src.length; break; } }
    stack[stack.length - 1].children.push({ type: 'text', text: src.slice(i, j) });
    i = j;
  }
  if (stack.length !== 1) throw new Error('Unclosed tags: ' + stack.slice(1).map((n) => n.name + '@' + n.line).join(', '));
  return root;
}
function lineOf(idx) { return tpl.slice(0, idx).split('\n').length; }

/* ───────── expressions ───────── */
const LITERAL = /^(true|false|null|undefined|-?\d+(\.\d+)?)$/;
function expr(e, scope) {
  e = e.trim();
  if (LITERAL.test(e)) return e;
  if (/^(['"]).*\1$/.test(e)) return e;
  let neg = '';
  while (e[0] === '!') { neg += '!'; e = e.slice(1).trim(); }
  if (!/^[A-Za-z_$][\w$]*(\.[\w$]+|\[\d+\])*$/.test(e)) throw new Error('Unsupported expression: ' + e);
  const head = e.split(/[.[]/)[0];
  const base = scope.has(head) ? e : 'v.' + e;
  return neg + safeChain(base);
}
// Optional chaining beyond the first segment so a missing view-model branch never throws.
function safeChain(p) {
  const parts = p.split('.');
  if (parts.length <= 2) return p;
  return parts[0] + '.' + parts[1] + parts.slice(2).map((s) => '?.' + s).join('');
}
const MUSTACHE = /\{\{([\s\S]*?)\}\}/g;
function interp(str, scope) {
  // returns { kind: 'static', value } | { kind: 'expr', code }
  const m = str.match(/^\s*\{\{([\s\S]*?)\}\}\s*$/);
  if (m) return { kind: 'expr', code: expr(m[1], scope) };
  if (!MUSTACHE.test(str)) return { kind: 'static', value: str };
  MUSTACHE.lastIndex = 0;
  let out = '`';
  let last = 0;
  str.replace(MUSTACHE, (all, e, off) => {
    out += str.slice(last, off).replace(/[`\\$]/g, '\\$&');
    out += '${' + expr(e, scope) + ' ?? \'\'}';
    last = off + all.length;
  });
  out += str.slice(last).replace(/[`\\$]/g, '\\$&') + '`';
  return { kind: 'expr', code: out };
}

/* ───────── attributes ───────── */
const camel = (s) => s.replace(/-([a-z])/g, (_, c) => c.toUpperCase());
const DOM_RENAME = { class: 'className', for: 'htmlFor', tabindex: 'tabIndex', crossorigin: 'crossOrigin', readonly: 'readOnly', maxlength: 'maxLength', autocomplete: 'autoComplete', autofocus: 'autoFocus', spellcheck: 'spellCheck', 'accept-charset': 'acceptCharset', colspan: 'colSpan', rowspan: 'rowSpan', enterkeyhint: 'enterKeyHint', inputmode: 'inputMode' };
const SVG_KEBAB = /^(stroke|fill|stop|font|text|clip|stroke-|marker|dominant|alignment|color-|shape-|vector-)/;
let hoverRules = [];
let hoverSeq = 0;
function styleObject(str, scope) {
  // split on ; not inside parens
  const decls = [];
  let depth = 0; let cur = '';
  for (const ch of str) {
    if (ch === '(') depth++;
    if (ch === ')') depth--;
    if (ch === ';' && depth === 0) { decls.push(cur); cur = ''; continue; }
    cur += ch;
  }
  decls.push(cur);
  const props = [];
  for (const d of decls) {
    const c = d.indexOf(':');
    if (c < 0) { if (d.trim()) throw new Error('Bad style decl: ' + d); continue; }
    const prop = d.slice(0, c).trim();
    const val = d.slice(c + 1).trim();
    if (!prop) continue;
    const key = prop.startsWith('--') ? JSON.stringify(prop) : (prop.startsWith('-webkit-') ? 'Webkit' + camel(prop.replace(/^-webkit-/, '-')) : camel(prop));
    const iv = interp(val, scope);
    props.push(key + ': ' + (iv.kind === 'static' ? JSON.stringify(iv.value) : iv.code));
  }
  return '{ ' + props.join(', ') + ' }';
}
function pseudoClass(kind, css) {
  const cls = 'tk' + PREFIX.toLowerCase() + kind[0] + (++hoverSeq).toString(36);
  const body = css.split(';').map((d) => d.trim()).filter(Boolean).map((d) => d + ' !important').join('; ');
  const sel = kind === 'focus' ? `.${cls}:focus-within, .${cls}:focus` : `.${cls}:${kind}`;
  hoverRules.push(`${sel} { ${body}; }`);
  return cls;
}

function attrsToJsx(node, scope, isComponent) {
  const out = [];
  const classes = [];
  for (let [name, val] of node.attrs) {
    if (name === 'component-from-global-scope' || name.startsWith('hint-') || name === 'data-comment-anchor') continue;
    if (val == null) { out.push(isComponent ? camel(name) : (DOM_RENAME[name] || name)); continue; }
    if (name === 'dc-props') { out.push('{...' + interp(val, scope).code + '}'); continue; }
    if (name.startsWith('style-')) {
      if (/\{\{/.test(val)) throw new Error('dynamic ' + name + ' not supported');
      classes.push(JSON.stringify(pseudoClass(name.slice(6), val)));
      continue;
    }
    if (name === 'style') {
      out.push('style={' + styleObject(val, scope) + '}');
      continue;
    }
    if (name === 'class') { const iv = interp(val, scope); classes.push(iv.kind === 'static' ? JSON.stringify(iv.value) : iv.code); continue; }
    let key;
    if (isComponent) key = (name.startsWith('aria-') || name.startsWith('data-')) ? name : camel(name);
    else if (DOM_RENAME[name]) key = DOM_RENAME[name];
    else if (name.startsWith('aria-') || name.startsWith('data-')) key = name;
    else if (SVG_KEBAB.test(name) && name.includes('-')) key = camel(name);
    else if (/^on[a-z]/.test(name)) key = 'on' + name[2].toUpperCase() + name.slice(3);
    else key = name;
    const iv = interp(val, scope);
    if (iv.kind === 'static') {
      let v = iv.value;
      if (name === 'src' && v.startsWith('assets/')) v = '/brand/' + v.slice('assets/'.length);
      if (isComponent && /^-?\d+(\.\d+)?$/.test(v)) out.push(key + '={' + v + '}');
      else out.push(key + '=' + JSON.stringify(v));
    } else out.push(key + '={' + iv.code + '}');
  }
  if (classes.length) out.push('className={' + (classes.length === 1 ? classes[0] : '[' + classes.join(', ') + '].filter(Boolean).join(" ")') + '}');
  return out;
}

/* ───────── emit ───────── */
const files = [];
function compName(exprText) {
  const base = exprText.replace(/^v\./, '').split(/[.?]+/).filter(Boolean).map((s) => s[0].toUpperCase() + s.slice(1)).join('');
  return PREFIX + base;
}
function indent(n) { return '  '.repeat(n); }
function text(t, scope) {
  if (!t.trim()) return t.includes('\n') ? null : (t.length ? '{" "}' : null);
  const lead = /^\s/.test(t) ? ' ' : '';
  const trail = /\s$/.test(t) ? ' ' : '';
  const body = t.replace(/\s+/g, ' ').trim();
  let out = '';
  let last = 0;
  body.replace(MUSTACHE, (all, e, off) => {
    out += jsxText(body.slice(last, off));
    out += '{' + expr(e, scope) + '}';
    last = off + all.length;
  });
  out += jsxText(body.slice(last));
  return (lead ? '{" "}' : '') + out + (trail ? '{" "}' : '');
}
function jsxText(s) {
  if (!s) return '';
  if (/[{}<>]/.test(s)) return '{' + JSON.stringify(s) + '}';
  return s.replace(/&nbsp;/g, ' ').replace(/&amp;/g, '&');
}
function emitChildren(children, scope, d, ctx) {
  const parts = [];
  for (const c of children) {
    const s = emit(c, scope, d, ctx);
    if (s != null && s !== '') parts.push(s);
  }
  return parts;
}
function wrapFragment(parts, d) {
  if (parts.length === 1 && parts[0].trim().startsWith('<')) return parts[0];
  return indent(d) + '<>\n' + parts.map((p) => p.startsWith(' ') ? p : indent(d + 1) + p).join('\n') + '\n' + indent(d) + '</>';
}
function emit(node, scope, d, ctx) {
  if (node.type === 'text') { const t = text(node.text, scope); return t == null ? null : indent(d) + t; }
  const name = node.name;
  const attr = Object.fromEntries(node.attrs.map(([k, v]) => [k, v]));
  if (name === 'sc-if') {
    const cond = interp(attr.value, scope).code;
    const splitHere = ctx.split && (/^v\.scr\??\.\w+$/.test(cond) || ctx.depth0);
    const inner = emitChildren(node.children, scope, d + 1, { ...ctx, depth0: false });
    if (!inner.length) return null;
    if (splitHere && scope.size === 0) {
      const cname = compName(cond);
      const body = wrapFragment(inner.map((p) => p.replace(new RegExp('^' + indent(d + 1)), indent(2))), 2);
      files.push({ name: cname, body });
      return indent(d) + '{' + cond + ' ? <' + cname + ' v={v} /> : null}';
    }
    return indent(d) + '{' + cond + ' ? (\n' + wrapFragment(inner, d + 1) + '\n' + indent(d) + ') : null}';
  }
  if (name === 'sc-for') {
    const list = interp(attr.list, scope).code;
    const as = attr.as || 'item';
    const sc = new Set(scope); sc.add(as);
    const idx = 'i' + scope.size;
    const inner = emitChildren(node.children, sc, d + 2, { ...ctx, depth0: false });
    if (!inner.length) return null;
    const key = `${as} != null && typeof ${as} === 'object' && (${as}.id ?? ${as}.key) != null ? String(${as}.id ?? ${as}.key) + ':' + ${idx} : ${idx}`;
    return indent(d) + '{(' + list + ' || []).map((' + as + ', ' + idx + ') => (\n' +
      indent(d + 1) + '<Fragment key={' + key + '}>\n' + inner.join('\n') + '\n' + indent(d + 1) + '</Fragment>\n' + indent(d) + '))}';
  }
  let tag; let isComponent = false;
  if (name === 'x-import') {
    const g = attr['component-from-global-scope'];
    tag = 'DS.' + g.split('.').pop();
    isComponent = true;
  } else tag = name === 'linearGradient' || name === 'lineargradient' ? 'linearGradient' : name;
  const a = attrsToJsx(node, scope, isComponent);
  const open = '<' + tag + (a.length ? ' ' + a.join(' ') : '');
  const kids = emitChildren(node.children, scope, d + 1, { ...ctx, depth0: false });
  if (!kids.length) return indent(d) + open + ' />';
  return indent(d) + open + '>\n' + kids.join('\n') + '\n' + indent(d) + '</' + tag + '>';
}

const tree = parse(tpl);
const top = emitChildren(tree.children, new Set(), 2, { split: true, depth0: true });
const rootName = PREFIX + 'View';
files.push({ name: rootName, body: wrapFragment(top, 2), root: true });

fs.mkdirSync(outDir, { recursive: true });
for (const f of files) {
  const used = new Set();
  for (const g of files) if (g !== f && f.body.includes('<' + g.name + ' ')) used.add(g.name);
  const imports = [
    "import { Fragment } from 'react';",
    "import { DS } from '@/ds';",
    ...[...used].map((n) => `import ${n} from './${n}';`),
  ];
  const src = `/* Generated from ${path.basename(input)} by scripts/convert-dc.mjs. Edit the generator or regenerate rather than hand-editing structure. */\n` +
    `/* eslint-disable */\n` + imports.join('\n') + '\n\n' +
    `export default function ${f.name}({ v }) {\n  return (\n${f.body}\n  );\n}\n`;
  fs.writeFileSync(path.join(outDir, f.name + '.jsx'), src);
}
if (CSS_OUT) fs.writeFileSync(CSS_OUT, `/* Generated hover/focus rules from ${path.basename(input)} (style-hover / style-focus). */\n` + hoverRules.join('\n') + '\n');
console.log('wrote', files.length, 'files:', files.map((f) => f.name).join(', '), '| pseudo rules:', hoverRules.length);
