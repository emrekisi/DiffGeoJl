// The page in a real browser: node web/test/browser.mjs ADDRESS FOLDER [NAME…]
//
// ADDRESS is the address of a running service and FOLDER an empty folder for downloads. Each check acts as
// a reader would, with mouse, keyboard and files, and looks at what the page then shows. The checks have
// pages of their own and run side by side. The last line of the output is JSON with the results.
import { mkdirSync, readdirSync, readFileSync, writeFileSync } from 'node:fs';
import { join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { launch, pause } from './chrome.mjs';

const [address, place, ...wanted] = process.argv.slice(2), folder = resolve(place), HEAVY = ['(u + 1)^7*exp(sin(u*v)*cos(u + v))', '(v + 1)^7*sin(exp(sin(u*v)*cos(u + v)))', 'cos(exp(sin(u*v)*cos(u + v)))'];
let count = 0;
const same = (found, expected, words = '') => { count++; const [a, b] = [found, expected].map(x => JSON.stringify(x)); if (a !== b) throw new Error(`${words}: found ${a}, expected ${b}`); };
const holds = (x, words) => { count++; if (!x) throw new Error(words); };
const text = (p, selector) => p.get(`document.querySelector(${JSON.stringify(selector)})?.textContent ?? null`), all = (p, selector) => p.get(`[...document.querySelectorAll(${JSON.stringify(selector)})].map(x => x.textContent.trim())`);
const field = name => `[data-field="${name}"]`, says = words => `document.querySelector('#state').textContent.startsWith(${JSON.stringify(words)})`, calculated = says('Calculated');
const open = async (b, example, options) => { const p = await b.page(options); await p.open(`${address}?example=${example}`); await p.wait(calculated); return p; };
/** Click a button by its words. */
async function press(p, words, within = 'body') {
  holds(await p.get(`(() => { document.querySelectorAll('[data-pressed]').forEach(x => delete x.dataset.pressed); const x = [...document.querySelectorAll(${JSON.stringify(`${within} button, ${within} a, ${within} label, ${within} summary`)})].find(x => x.textContent.trim().startsWith(${JSON.stringify(words)}) && x.checkVisibility()); if (x) x.dataset.pressed = ''; return !!x; })()`), `there is no button "${words}"`);
  await p.click('[data-pressed]');
}
/** The drawn figure as an image, as soon as it is steady and `right(image)` holds. It stands on plain white, since a browser can round the dots of the background differently each time. */
async function drawing(p, words = 'the figure', right = () => true) {
  const [x, y, width, height] = await p.get(`(() => { const d = document.querySelector('.drawing'); d.closest('.plate').style.background = '#fff'; d.scrollIntoView({ block: 'center' }); const r = d.getBoundingClientRect(); return [r.x + scrollX, r.y + scrollY, r.width, r.height]; })()`);
  await p.mouse('mouseMoved', 1, 1);                                              // a pointer over the figure marks a sample
  for (let last = '', k = 0; k < 50; k++) { await pause(100); const { data } = await p.send('Page.captureScreenshot', { format: 'png', captureBeyondViewport: true, clip: { x, y: y + 60, width, height: height - 100, scale: 1 } }); if (data === last && right(data)) { count++; return data; } last = data; }
  throw new Error(words);
}
const saved = async (where, name) => { for (let k = 0; k < 200; k++) { const f = readdirSync(where).find(x => name.test(x) && !x.endsWith('.crdownload')); if (f) return join(where, f); await pause(50); } throw new Error(`${name} was not saved`); };
/** The texts of a plane figure that leave it or cover each other. */
const crowded = p => p.get(`(() => { const s = document.querySelector('.drawing svg'); if (!s) return []; const r = s.getBoundingClientRect(), all = [...s.querySelectorAll('text')].map(x => [x.textContent, x.getBoundingClientRect()]);
  return all.filter(([, a], i) => a.left < r.left - 1 || a.right > r.right + 1 || a.top < r.top - 1 || a.bottom > r.bottom + 1 || all.some(([, b], j) => j > i && a.left < b.right - 1 && b.left < a.right - 1 && a.top < b.bottom - 2 && b.top < a.bottom - 2)).map(x => x[0]); })()`);
/** What a page shows when a check fails: the line beside the button, the message above the results and the list of calculations. */
const shown = p => p.get(`[['state', '#state'], ['message', '#alarm'], ['calculations', '#history']].map(([name, x]) => name + ': ' + (document.querySelector(x)?.innerText.trim() || 'none')).join(', ')`).then(x => ` [${x}]`, () => '');
const nothingElse = p => { same(p.errors, [], 'errors of the page'); same(p.requests.filter(x => !x.startsWith(address) && !/^(data|blob):/.test(x)), [], 'requests to other places'); };

const checks = {
  async start(b) {
    const p = await b.page(); await p.open(address); await p.wait(calculated);
    same(await text(p, '#result-title'), 'Geodesic on a cylinder', 'the first example'); same(await text(p, '#engine'), 'Ready'); holds(await p.get(`document.querySelector('header img').naturalWidth > 0`), 'the sign is missing');
    holds(await p.get(`document.fonts.check('16px Plex') && document.fonts.check('16px Newsreader')`), 'the fonts are missing'); same(await all(p, '.plate .tabs button'), ['Surface', 'K over the domain', 'H over the domain', 'Development']);
    holds(await p.get(`(() => { const r = document.querySelector('.drawing').getBoundingClientRect(); return r.top > 0 && r.bottom < innerHeight; })()`), 'the figure is not in view at the start'); holds(await p.get(`(() => { const r = document.querySelector('#calculate').getBoundingClientRect(); return r.bottom <= innerHeight; })()`), 'the button is not in view at the start');
    same(await text(p, '[data-run]  .status'), 'left the chart'); nothingElse(p);
  },
  /** Every example is calculated without a problem and fits into the page. */
  async examples(b) {
    const names = await (async () => { const p = await b.page(); await p.open(address); return p.wait(`(() => { const x = [...document.querySelectorAll('#example option')].map(x => x.value).filter(x => x && !x.startsWith('blank')); return x.length ? x : null; })()`); })(); same(names.length, 17, 'examples');
    const queue = [...names]; await Promise.all([1, 2].map(async () => {
      while (queue.length) {
        const name = queue.shift(), p = await open(b, name); same(await all(p, '.notice.warn strong'), [], `problems of ${name}`); same(await p.get(`!!document.querySelector('.plate canvas, .plate svg')`), name !== 'thin-chart', `a figure of ${name}`);
        holds(await p.get('document.documentElement.scrollWidth <= innerWidth'), `${name} is wider than the page`); for (const k of (await all(p, '.plate .tabs button')).keys()) { await p.get(`document.querySelectorAll('.plate .tabs button')[${k}].click()`); await pause(60); same(await crowded(p), [], `texts in figure ${k + 1} of ${name}`); } nothingElse(p);
      }
    }));
  },
  /** Turn, zoom, move and reset the figure with the mouse and with the keyboard. */
  async figure(b) {
    const p = await open(b, 'saddle'), first = await drawing(p);
    await p.drag('.drawing', 120, 40); await drawing(p, 'the mouse does not turn the figure', x => x !== first); await p.click('[data-tool=reset]'); await drawing(p, 'the reset does not lead back', x => x === first);
    await p.get(`document.querySelector('.drawing').focus()`); await p.key('Home'); const start = await drawing(p), seen = [start];         // with the frame that marks the focus
    for (const [key, more] of [['ArrowLeft'], ['ArrowUp'], ['+', { text: '+' }], ['ArrowRight', { shift: true }]]) { await p.key(key, more); seen.push(await drawing(p, `the key ${key} changes nothing`, x => !seen.includes(x))); }
    await p.key('Home'); await drawing(p, 'the key Home does not lead back', x => x === start); await p.get('document.activeElement.blur()');
    await press(p, 'Normals', '.layers'); await drawing(p, 'the normals stay', x => x !== first); await press(p, 'Normals', '.layers'); await drawing(p, 'the normals do not return', x => x === first); await p.choose('.color select', 'H'); await drawing(p, 'the colours stay', x => x !== first); holds((await text(p, '.legend')).includes('mean curvature'), 'the legend does not follow');
    // The sliders choose a sample, and the page shows its values from the table.
    const before = await text(p, '.readout'); await p.get(`document.querySelector('.sliders input').focus()`); await p.key('ArrowRight'); const after = await text(p, '.readout'); holds(before !== after && /Gaussian curvature K/.test(after), 'the slider shows no other values');
    await p.click('[data-tool=expand]'); holds(await p.get(`document.querySelector('.plate').classList.contains('expanded')`), 'the figure does not expand'); await p.key('Escape'); holds(!await p.get(`document.querySelector('.plate').classList.contains('expanded')`), 'Escape does not close it'); nothingElse(p);
  },
  /** The moving frame of a curve and its plane figures. */
  async frame(b) {
    const p = await open(b, 'helix'), first = await drawing(p); await p.get(`(() => { const x = document.querySelector('.sliders input'); x.value = 150; x.dispatchEvent(new Event('input')); })()`); await drawing(p, 'the frame does not move', x => x !== first);
    holds(/κ0\.4/.test(await text(p, '.readout')), 'the curvature at the sample'); await press(p, 'Torsion', '.plate .tabs'); holds((await text(p, '.plate svg title')).includes('Torsion'), 'the graph of the torsion'); nothingElse(p);
  },
  /** Change the constant of an example, calculate again and go back. */
  async edit(b) {
    const p = await open(b, 'sphere'), K = () => p.get(`document.querySelector('[data-quantity=gaussian_curvature] math').getAttribute('aria-label')`); same(await K(), 'K = 1/R^2');
    await p.type(field('components.2'), '3*R*cos(u)'); await p.wait(says('Ready')); holds((await text(p, '#stale')).startsWith('These are the results of calculation 1. The form has changed'), 'old results without a remark'); holds(await p.get(`document.querySelector('#reading math').getAttribute('aria-label').includes('3 R cos(u)') || document.querySelector('#reading math').getAttribute('aria-label').includes('3*R*cos(u)')`), 'the new request is not shown as it was read');
    same(await K(), 'K = 1/R^2', 'the old results change while the form is edited'); await p.key('Enter', { text: '\r' }); await p.wait(calculated); holds(await K() !== 'K = 1/R^2', 'the results did not change'); same(await text(p, '#stale'), ''); same((await all(p, '#history option')).length, 2);
    await p.choose('#history', '1'); same(await K(), 'K = 1/R^2', 'the first calculation'); await press(p, 'Return to its request'); same(await p.get(`document.querySelector('${field('components.2')}').value`), 'R*cos(u)'); await p.wait(calculated); nothingElse(p);
  },
  /** An answer that comes late changes neither the results nor the reading of a newer request. */
  async late(b) {
    const p = await b.page(); await p.open(`${address}?example=blank-surface`); await p.wait(says('Fill in'));
    for (const [k, x] of HEAVY.entries()) await p.type(field(`components.${k}`), x); for (const k of [0, 1]) { await p.type(field(`domain.${k}.lower`), '0'); await p.type(field(`domain.${k}.upper`), '1'); } await p.wait(says('Ready')); await p.click('#calculate'); await p.wait(says('Calculating:'));
    for (const [k, x] of ['u', 'v', 'u*v'].entries()) await p.type(field(`components.${k}`), x); await p.click('#calculate'); await p.wait(calculated); await pause(700); same(await p.get(`document.querySelector('.statement math').getAttribute('aria-label')`), 'X(u, v) = (u, v, u*v)', 'the shown statement');
    const list = await all(p, '#history option'); holds(list.length === 1 || list.some(x => x.includes('stopped')), 'the replaced calculation is not marked'); nothingElse(p);
  },
  /** The form keeps its place when results come and wherever the page is scrolled, and its buttons keep theirs beside a long line. A click would miss them otherwise. */
  async steady(b) {
    const PLACES = `['#problem', '#calculate'].map(x => Math.round(document.querySelector(x).getBoundingClientRect().top))`, p = await b.page(), end = () => p.get(`(() => { scrollTo(0, document.documentElement.scrollHeight); return ${PLACES}; })()`);
    await p.open(`${address}?example=blank-surface`); await p.wait(says('Fill in')); const first = await p.get(PLACES); for (const [k, x] of ['u', 'v', 'u*v'].entries()) await p.type(field(`components.${k}`), x);
    same(await end(), first, 'the places without results, at the end of the page'); await p.key('Enter', { text: '\r' }); await p.wait(calculated); same(await p.get(PLACES), first, 'the places when the results have come'); same(await end(), first, 'the places at the end of the results');
    same(await p.get(`(() => { const set = (x, text) => { document.querySelector(x).textContent = text; }; document.querySelector('#stop').hidden = false; set('#state', 'Calculating: Determinant of the first fundamental form …'); set('#clock', '12 s of at most 60 s'); return ${PLACES}; })()`), first, 'the places beside a long line'); nothingElse(p);
  },
  /** Errors stand at their fields, and an empty form asks for its fields only when it is sent. */
  async invalid(b) {
    const p = await b.page(); await p.open(`${address}?example=blank-surface`); await p.wait(says('Fill in')); same(await all(p, '#problem .problem'), [], 'messages at untouched fields');
    await p.click('#calculate'); await p.wait(`document.querySelectorAll('#problem .problem').length === 3`); same(await p.get(`document.activeElement.dataset.field`), 'components.0', 'the focus');
    await p.type(field('components.0'), 'u'); await p.type(field('components.1'), '2*cos(v'); await p.type(field('components.2'), 'w'); await p.wait(says('2 fields'));
    const words = await p.get(`[1, 2].map(k => document.getElementById(document.querySelector(\`[data-field="components.\${k}"]\`).getAttribute('aria-describedby')).textContent)`); holds(words[0].length > 10 && /w/.test(words[1]), `the messages say ${words}`); same(await p.get(`[0, 1, 2].map(k => document.querySelector(\`[data-field="components.\${k}"]\`).getAttribute('aria-invalid'))`), [null, 'true', 'true']);
    await p.type(field('components.1'), 'Base.run(`calc`)'); await p.wait(says('2 fields')); await p.type(field('components.1'), 'v'); await p.type(field('components.2'), '<img src=x onerror=alert(1)>'); await p.wait(says('One field')); holds(!await p.get(`!!document.querySelector('#fields img')`), 'a text became an element');
    await p.type(field('components.2'), 'u^2 + v^2'); await p.wait(says('Ready')); same(await all(p, '#problem .problem'), []); await p.click('#calculate'); await p.wait(calculated);
    // A field that was just corrected does not hold up the calculation, although the page has not read it again yet.
    await p.type(field('components.1'), 'w'); await p.wait(says('One field')); await p.type(field('components.1'), '2*v'); await p.click('#calculate'); await p.wait(calculated); same(await p.get(`document.querySelector('.statement math').getAttribute('aria-label')`), 'X(u, v) = (u, 2*v, u^2 + v^2)'); nothingElse(p);
  },
  /** Equations from an empty form, with a second unknown and a removed one. */
  async equations(b) {
    const p = await b.page(); await p.open(`${address}?example=blank-equations`); await p.wait(says('Fill in')); await p.type(field('rates.0'), '-3*y'); await p.type(field('initial.0'), '0'); await p.type(field('initial.1'), '5');
    await press(p, 'Add an unknown'); await p.type(field('parameters.2'), 'z'); same(await p.get(`[...document.querySelectorAll('fieldset .before')].map(x => x.textContent)`), ['y′', 'z′', 't', 'y(0)', 'z(0)'], 'the labels follow the names'); await p.click('[aria-label="Remove the unknown z"]');
    await press(p, 'Numerical solution', '#fields'); await p.type(field('run.to'), '2'); await p.wait(says('Ready')); await p.click('#calculate'); await p.wait(calculated); same(await p.get(`document.querySelector('#solution math').getAttribute('aria-label')`), 'y(t) = 5*exp(-3*t)');
    const last = await p.get(`(() => { document.querySelector('[data-focus=on]').click(); const r = [...document.querySelectorAll('.values tbody tr')].at(-1); return [...r.children].map(x => x.textContent); })()`); same(last.slice(0, 4), ['33', '2', '2', 'valid']); holds(Math.abs(Number(last[4].replace('−', '-')) - 5 * Math.exp(-6)) < 1e-8, `the last value is ${last[4]}`); nothingElse(p);
  },
  async cancel(b) {
    const p = await open(b, 'saddle'), type = async list => { for (const [k, x] of list.entries()) await p.type(field(`components.${k}`), x); }; await type(HEAVY); await p.wait(says('Ready')); await p.click('#calculate'); await p.wait(says('Calculating:')); same(await p.get(`document.querySelector('#results').getAttribute('aria-busy')`), 'true', 'the shown results are not marked');
    await p.wait(`/ s of at most /.test(document.querySelector('#clock').textContent)`); await p.click('#stop'); await p.wait(says('Cancelled'), 5); holds(await p.get(`document.querySelector('#stop').hidden`), 'the button Cancel stays'); await p.wait(`(document.querySelector('.notice.warn strong')?.textContent ?? '') === 'Cancelled.'`);
    await type(['u', 'v', 'u*v']); await p.wait(says('Ready')); await p.click('#calculate'); await p.wait(calculated); same(await p.get(`document.querySelector('.statement math').getAttribute('aria-label')`), 'X(u, v) = (u, v, u*v)'); nothingElse(p);
  },
  /** An open condition becomes an assumption of a new request, which keeps the old one. */
  async assume(b) {
    const where = join(folder, 'assume'); mkdirSync(where); const p = await open(b, 'cone', { downloads: where }), first = await text(p, '.digest'), status = () => text(p, '[data-quantity=gaussian_curvature] .status'); same(await status(), 'holds under open conditions');
    await p.click('[data-quantity=gaussian_curvature] .assume'); await p.wait(`document.querySelector('.digest').textContent !== ${JSON.stringify(first)}`); await p.wait(calculated); same(await status(), 'holds on the whole domain'); holds((await text(p, '#results .notice')).startsWith(`This request was derived from ${first} with one change`) || (await text(p, '#results .notice')).startsWith(`This request was derived from ${first} with 1 change`), await text(p, '#results .notice'));
    for (const name of ['Request', 'Previous request']) await press(p, name, '.files'); const [now, before] = [await saved(where, /(?<!previous)-request\.json$/), await saved(where, /previous-request\.json$/)].map(f => JSON.parse(readFileSync(f, 'utf8'))); same(before.joint ?? [], []); same(now.joint, ['u^2 + v^2 > 0']); nothingElse(p);
  },
  /** Save every file, open the archive again, and open one with a changed number. */
  async files(b) {
    const where = join(folder, 'files'); mkdirSync(where); const p = await open(b, 'cylinder', { downloads: where }); await p.drag('.drawing', 90, 0); const names = await all(p, '.files button'); holds(names.length >= 10, 'files'); for (let k = 0; k < names.length; k++) { await p.get(`document.querySelectorAll('.files button')[${k}].click()`); await pause(150); } await p.click('[data-tool=down]');
    const archive = await saved(where, /\.zip$/), start = async (name, n = 4) => [...readFileSync(await saved(where, name)).subarray(0, n)]; same(await start(/\.zip$/), [80, 75, 3, 4]); same(await start(/surface\.png$/), [137, 80, 78, 71]); holds(String.fromCharCode(...await start(/K\.svg$/, 5)) === '<svg ', 'the SVG file'); holds(readFileSync(await saved(where, /tex$/), 'utf8').includes('\\begin{document}'), 'the LaTeX file'); holds(readFileSync(await saved(where, /trajectory.*csv$/), 'utf8').split('\n').length > 33, 'the table');
    await p.file('#file', archive); await p.wait(`!!document.querySelector('[data-replay]')`); same(await p.get(`document.querySelector('[data-replay]').dataset.replay`), 'reproduced'); await p.wait(calculated); same(await p.get(`document.querySelector('${field('components.0')}').value`), '2*cos(u)');
    const record = JSON.parse(readFileSync(await saved(where, /record.*json$/), 'utf8')); record.results.points[1].values[0].numbers[0] += 0.001; record.request.torsion = undefined; const changed = join(where, 'changed.json'); writeFileSync(changed, JSON.stringify(record)); await p.file('#file', changed); await p.wait(`document.querySelector('[data-replay]')?.dataset.replay === 'drift'`); holds((await text(p, '#comparison table')).includes('results.points'), 'the place of the difference');
    const wrong = join(where, 'wrong.json'); writeFileSync(wrong, '{"schema": 1'); await p.file('#file', wrong); await p.wait(`document.querySelector('#alarm').textContent.includes('cannot be opened')`); nothingElse(p);
  },
  /** Names that have a meaning of their own in the files, in the tables or in the language of the page are only names here. */
  async names(b) {
    const where = join(folder, 'names'); mkdirSync(where); const p = await b.page({ downloads: where }), source = fileURLToPath(new URL('names.json', import.meta.url)), { based_on: old, ...first } = JSON.parse(readFileSync(source, 'utf8')), sorted = x => Object.entries(x).sort(), ENTERED = `JSON.stringify([...document.querySelectorAll('[data-field^="constants."]')].map(x => [x.value, document.querySelector('[data-field="' + x.dataset.field.replace('constants', 'values') + '"]').value]))`;
    const load = async (file, values) => { const expected = JSON.stringify(values); await p.file('#file', file); await p.wait(`${ENTERED} === ${JSON.stringify(expected)}`, 30).catch(async e => { throw new Error(`the form shows ${await p.get(ENTERED)}, expected ${expected}: ${e.message}`); }); await p.wait(calculated); count++; }, write = (name, x) => { const f = join(where, name); writeFileSync(f, JSON.stringify(x)); return f; };
    await p.open(`${address}?example=blank-surface`); await p.wait(says('Fill in')); await load(source, first.constants.map(n => [n, first.values[n]])); await p.type(field('values.0'), '5/4'); await p.wait(says('Ready')); await p.click('#calculate'); await p.wait(calculated);
    for (const name of ['Archive', 'Request', 'Previous request']) await press(p, name, '.files'); const [now, before] = [await saved(where, /(?<!previous)-request\.json$/), await saved(where, /previous-request\.json$/)].map(f => JSON.parse(readFileSync(f, 'utf8'))), values = { ...first.values, scene: '5/4' };
    same(sorted(now.values), sorted(values), 'the values in the saved request'); same(sorted(before.values), sorted(old.values), 'the values in the saved previous request');
    await load(write('ordinary.json', { ...first, constants: first.constants.map(n => `${n}x`), values: {}, components: ['u', 'v', '0'], figure: null, geodesic: null }), first.constants.map(n => [`${n}x`, ''])); await load(await saved(where, /\.zip$/), now.constants.map(n => [n, values[n]])); same(await p.get(`document.querySelector('[data-replay]').dataset.replay`), 'reproduced', 'the saved archive');
    // Every object has members such as `constructor`. A constant without a value keeps its empty field.
    const surface = { ...first, points: [], geodesic: null }, free = ['constructor', 'toString', 'hasOwnProperty']; await load(write('free.json', { ...surface, constants: free, values: {}, components: ['u', 'v', free.join(' + ')], figure: null }), free.map(n => [n, '']));
    // Parameters named like the curvatures. The values at the sample (1/2, -1/2) are 4/9 and 4/sqrt(27).
    await load(write('curvatures.json', { ...surface, parameters: ['K', 'H'], domain: first.domain.map((x, k) => ({ ...x, parameter: 'KH'[k] })), constants: [], values: {}, components: ['K', 'H', 'K^2 + H^2'] }), []);
    await p.get(`document.querySelectorAll('.sliders input').forEach((x, k) => { x.value = [3, 1][k]; x.dispatchEvent(new Event('input')); })`); same(await all(p, '.readout strong'), ['K = 1/2, H = −1/2', '(0.5, −0.5, 0.5)', '0.44444', '0.7698'], 'the values at the sample'); nothingElse(p);
  },
  /** Reach and use the page with the keyboard only. */
  async keyboard(b) {
    const p = await open(b, 'helix'), active = () => p.get(`(() => { const x = document.activeElement; return x.dataset.field ?? x.id ?? x.textContent; })()`), seen = []; await p.get('document.activeElement.blur()');
    for (let k = 0; k < 60; k++) { await p.key('Tab'); const x = await p.get(`(() => { const x = document.activeElement, r = x.getBoundingClientRect(); return { name: x.dataset.field || x.id || x.getAttribute('aria-label') || x.textContent.trim(), visible: r.width > 0 && getComputedStyle(x).outlineStyle !== 'none' }; })()`); holds(x.visible, `the focus is not visible at ${x.name}`); seen.push(x.name); }
    for (const x of ['notation-open', 'open', 'example', 'title', 'components.0', 'calculate']) holds(seen.includes(x), `the key Tab does not reach ${x}`); holds(seen.some(x => x.startsWith('Curve in space. Use the arrow keys')), 'the key Tab does not reach the figure');
    await p.get(`document.querySelector('#notation-open').focus()`); await p.key('Enter', { text: '\r' }); holds(await p.get(`document.querySelector('#notation').open`), 'the notation does not open'); await p.key('Escape'); await pause(100); holds(!await p.get(`document.querySelector('#notation').open`), 'the notation does not close'); same(await active(), 'notation-open'); nothingElse(p);
  },
  async narrow(b) {
    const p = await open(b, 'cylinder', { width: 360, height: 740 }); holds(await p.get('document.documentElement.scrollWidth <= 360'), 'the page is wider than the screen'); holds(!await p.get(`document.querySelector('#fields').checkVisibility()`), 'the form hides the results'); await p.click('#edit'); holds(await p.get(`document.querySelector('#fields').checkVisibility()`), 'the form does not open');
    await p.type(field('components.2'), '2*v'); await p.wait(says('Ready')); await p.click('#calculate'); await p.wait(calculated); holds(await p.get('document.documentElement.scrollWidth <= 360'), 'the page is wider than the screen after a calculation'); nothingElse(p);
  },
  /** Two browsers at the same time. Each one has its own results. */
  async separate(b) {
    const [p, q] = await Promise.all([open(b, 'sphere'), open(b, 'linear')]); same([await text(p, '#result-title'), await text(q, '#result-title')], ['Sphere of radius R', 'Linear equation']); same((await all(p, '#history option')).length, 1);
    await q.open('about:blank'); await p.type(field('values.0'), '3'); await p.wait(says('Ready')); await p.click('#calculate'); await p.wait(calculated); same((await all(p, '#history option')).length, 2); nothingElse(p); nothingElse(q);
  },
};
/** The figure and the values without WebGL. */
const without = { async painter(b) { const p = await open(b, 'saddle'), first = await drawing(p); await p.drag('.drawing', 120, 40); await drawing(p, 'the painted figure does not turn', x => x !== first); holds((await all(p, '.values tbody tr')).length > 10, 'the table'); holds(await p.get(`(() => { const c = document.querySelector('.layer-objects'), d = c.getContext('2d').getImageData(0, 0, c.width, c.height).data; let n = 0; for (let k = 3; k < d.length; k += 4) n += d[k] > 0; return n > d.length / 80; })()`), 'nothing is painted'); nothingElse(p); } };

const results = [], use = (list, options) => async () => {
  const names = Object.keys(list).filter(n => !wanted.length || wanted.includes(n)); if (!names.length) return; const b = await launch(options);
  try {
    const queue = [...names]; await Promise.all([1, 2, 3].map(async () => { while (queue.length) { const name = queue.shift(), t = Date.now(); let problem = ''; const pages = [], own = { page: async o => { const p = await b.page(o); pages.push(p); return p; } };
      try { await list[name](own); } catch (e) { problem = e.message; for (const p of pages) problem += await shown(p); } for (const p of pages) { await p.open('about:blank').catch(() => {}); await p.dispose().catch(() => {}); } results.push({ name, seconds: (Date.now() - t) / 1000, problem }); console.log(`${problem ? 'FAILED' : 'passed'} ${name} (${((Date.now() - t) / 1000).toFixed(1)} s)${problem ? `: ${problem}` : ''}`); } }));
  } finally { await b.close(); }
};
await use(checks)(); await use(without, { webgl: false })();
console.log(JSON.stringify({ checks: count, results })); process.exitCode = results.some(x => x.problem) ? 1 : 0;
