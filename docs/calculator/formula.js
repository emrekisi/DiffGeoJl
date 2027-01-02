// Formulas and labels. The service sends a formula as a tree of MathML elements, for example
// ["mfrac", ["mn", "1"], ["mi", "R"]], and a label as parts with a style, for example [["K", "symbol"]].
// Both become elements one by one. No text is ever read as HTML.

/** An element with attributes, properties that start with "on", and children. */
export function el(tag, attributes = {}, ...children) {
  const [name, ...classes] = tag.split('.'), out = document.createElement(name || 'div'); if (classes.length) out.className = classes.join(' ');
  for (const [k, v] of Object.entries(attributes)) {
    if (v === null || v === undefined || v === false) continue;
    if (k.startsWith('on')) out.addEventListener(k.slice(2), v); else if (k === 'dataset') Object.assign(out.dataset, v); else if (k in out && typeof v !== 'string') out[k] = v; else out.setAttribute(k, v === true ? '' : v);
  }
  out.append(...children.flat(Infinity).filter(x => x !== null && x !== undefined && x !== false)); return out;
}
export function icon(name, more = '') {
  const NS = 'http://www.w3.org/2000/svg', s = document.createElementNS(NS, 'svg'), u = document.createElementNS(NS, 'use');
  s.setAttribute('class', `i ${more}`.trim()); s.setAttribute('aria-hidden', 'true'); u.setAttribute('href', `#${name}`); s.append(u); return s;
}

const MATH = 'http://www.w3.org/1998/Math/MathML', TAGS = new Set(['mrow', 'mi', 'mn', 'mo', 'mtext', 'mfrac', 'msqrt', 'msup', 'msub', 'msubsup', 'mtable', 'mtr', 'mtd', 'mspace']);
function mathElement([tag, ...rest]) {
  if (!TAGS.has(tag)) throw new Error('unknown element of a formula');
  if (tag === 'msup' && /^′+$/.test(rest[1][1])) {                                 // the sign ′ is raised already
    const x = document.createElementNS(MATH, 'mrow'), prime = mathElement(rest[1]); prime.setAttribute('lspace', '0'); prime.setAttribute('rspace', '0'); x.append(mathElement(rest[0]), prime); return x;
  }
  const out = document.createElementNS(MATH, tag);
  if (tag === 'mspace') out.setAttribute('width', rest[0]);
  else for (const x of rest) out.append(typeof x === 'string' ? x : mathElement(x));
  if (tag === 'mo' && rest[0] === '|') out.setAttribute('stretchy', 'true');
  return out;
}
/** A formula of the service. One that is too long to be typeset is shown as its exact text. */
export function formula(x, block = false) {
  if (!x.math) return el('code.plain-formula', { tabindex: x.text.length > 400 ? '0' : null }, x.text);
  const out = document.createElementNS(MATH, 'math'); out.setAttribute('display', block ? 'block' : 'inline'); if (block) out.setAttribute('displaystyle', 'true');
  out.append(mathElement(x.math)); out.setAttribute('aria-label', x.text); return out;
}

/** Symbols are in italics, and so are the letters of an index. */
const slanted = (text, style) => style === 'symbol' || style === 'lower' && /^\p{L}+$/u.test(text);
/** A label with symbols and raised or lowered parts. */
export function label(parts) {
  return parts.map(([text, style]) => style === 'symbol' ? el('i.symbol', {}, text) : style === 'upper' ? el('sup', {}, text) : style === 'lower' ? el(slanted(text, style) ? 'sub.symbol' : 'sub', {}, text) : text);
}
export const plain = parts => parts.map(([text]) => text).join('');

const fontOf = ([text, style], size, bold) => { const italic = slanted(text, style), small = style === 'upper' || style === 'lower'; return `${italic ? 'italic ' : ''}${bold ? '600 ' : ''}${(small ? 0.72 : 1) * (italic ? 1.12 : 1) * size}px ${italic ? 'Newsreader, Georgia, serif' : 'Plex, "Segoe UI", Arial, sans-serif'}`; };
export function labelWidth(c, parts, size, bold = false) { return parts.reduce((s, part) => { c.font = fontOf(part, size, bold); return s + c.measureText(part[0]).width; }, 0); }
/** Draw a label on a canvas. `x` is its left end, its right end or its middle. */
export function drawLabel(c, parts, x, y, { size = 13, align = 'left', color = '#191919', halo = false, bold = false } = {}) {
  const w = labelWidth(c, parts, size, bold), left = align === 'center' ? x - w / 2 : align === 'right' ? x - w : x; c.save(); c.textAlign = 'left'; c.textBaseline = 'middle';
  c.fillStyle = color; c.strokeStyle = '#ffffffe6'; c.lineWidth = 4; c.lineJoin = 'round';
  // The halo of the whole label comes first, so that no part covers the one before it.
  for (const write of halo ? ['strokeText', 'fillText'] : ['fillText']) {
    let at = left;
    for (const [text, style] of parts) { c.font = fontOf([text, style], size, bold); c[write](text, at, y + (style === 'upper' ? -0.36 * size : style === 'lower' ? 0.26 * size : 0)); at += c.measureText(text).width; }
  }
  c.restore();
}
