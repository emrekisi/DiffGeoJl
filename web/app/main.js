// The page: it connects the form, the service and the results. Every calculation is an object of its own
// with the request that it belongs to. An answer that comes late can therefore never change another one.
import { el, formula, icon } from './formula.js';
import { blank, Form } from './form.js';
import { Results } from './results.js';
import * as service from './service.js';

const $ = s => document.querySelector(s), state = { presets: [], list: [], shown: null, running: null, last: null, text: '', verdict: null, wrong: null, number: 0, limits: null };
const say = (text, kind = '') => { if ($('#state').textContent !== text) $('#state').textContent = text; $('#state').className = kind; };
/** One line about the request in the form: what runs, how its calculation ended, or what the service found when it read it. */
function tell() {
  const r = state.running, c = [state.last, ...state.list].findLast(x => x?.ended && x.text === state.text);
  if (r) say(r.status === 'queued' ? 'Waiting for a free process …' : `Calculating${r.kind === 'replay' ? ' the file again' : ''}${r.progress ? `: ${r.progress}` : ''} …`);
  else if (c) say(c.status === 'finished' ? 'Calculated' : c.status === 'cancelled' ? 'Cancelled' : c.message, { finished: 'good', cancelled: '' }[c.status] ?? 'bad');
  else say(...state.verdict ?? ['Reading the request …']);
}
const alarm = text => { $('#alarm').replaceChildren(text ? el('p.notice.warn', {}, text, el('button.remove', { type: 'button', 'aria-label': 'Close this message', onclick: () => alarm('') }, icon('close'))) : ''); };
const form = new Form($('#fields'), { changed: edited });
const results = new Results($('#results'), {
  assume: k => assume(k, state.shown.record.request), picture: (canvas, id) => canvas.toBlob(b => service.save(b, `diffgeojl-${id}.png`), 'image/png'),
  download: (name, view) => service.download(state.shown.id, name, view).catch(e => alarm(e.status === 404 ? 'These results have expired. Calculate the request again.' : e.message)),
});

// How long a calculation has been running, once this takes more than a moment.
setInterval(() => { const r = state.running, s = r?.began ? Math.round((Date.now() - r.began) / 1000) : 0; $('#clock').textContent = s > 2 ? `${s} s${state.limits ? ` of at most ${state.limits.time} s` : ''}` : ''; }, 500);

// ---- the request while it is edited ----
let timer, reviewing;
function edited() {
  state.text = JSON.stringify(form.request()); state.verdict = null; clearTimeout(timer); reviewing?.abort(); stale();
  form.reading.classList.add('older'); tell(); timer = setTimeout(review, 300, state.text);
}
async function review(text) {
  const control = reviewing = new AbortController(), current = () => state.text === text && !control.signal.aborted; let id;
  try {
    id = await service.submit('review', text); let last, found;
    for await (const x of service.follow(id, control.signal)) { last = x; found = x.parts[0]?.[1] ?? found; }
    if (!current()) return;
    if (last.status === 'finished') { form.report([]); read(found); } else if (last.status === 'invalid') wrong(last.issues); else judge(last.message, 'bad');
  } catch (e) {
    if (e.name === 'AbortError') { service.cancel(id); return; }
    if (current()) e.status === 400 && e.issues.length ? wrong(e.issues) : judge(e.message, 'bad');
  }
}
function judge(...words) { state.verdict = words; tell(); }
function wrong(issues) {
  state.wrong = state.text; const shown = form.report(issues), n = shown.length, others = issues.filter(x => !form.locate(x.field)); form.reading.classList.remove('older');
  form.reading.replaceChildren(...others.map(x => el('p.problem', {}, x.message)), n ? '' : el('p.hint', {}, 'The request appears here as it is understood, once the fields are filled in.'));
  judge(n ? n === 1 ? 'One field needs a correction' : `${n} fields need a correction` : 'Fill in the empty fields', n ? 'bad' : '');
}
/** Show how the service understood the request, with the conditions that the formulas need by themselves. */
function read({ interpretation: i, request }) {
  const open = i.inferred.filter(k => k.status !== 'proved' && k.status !== 'assumed'), list = [...i.domain, ...i.hypotheses], notes = i.notes.filter(x => x.startsWith('The decimal'));
  form.reading.classList.remove('older');
  form.reading.replaceChildren(el('h3', {}, 'Read as'), el('div.scroll', { tabindex: '0', role: 'group', 'aria-label': 'Statement' }, ...i.statement.map(x => formula(x, true))), el('p.where', {}, ...list.flatMap((x, k) => [k ? ', ' : 'for ', formula(x)])),
    i.figure?.length ? el('p.where', {}, ...i.figure.flatMap((x, k) => [k ? ', ' : 'Figure over ', formula(x)])) : '', open.length ? el('div.conditions', {}, el('ul', {}, open.map(k => results.condition({ ...k, assume: k.assume })))) : '', ...notes.map(x => el('p.hint', {}, x)));
  form.reading.querySelectorAll('.assume').forEach((b, k) => { const c = open.filter(x => x.assume)[k].assume; b.replaceWith(el('button.assume', { type: 'button', title: 'Make a new request with this assumption', onclick: () => assume(c, request) }, 'Assume it')); });
  judge(open.length ? `Ready, with ${open.length === 1 ? 'one open condition' : `${open.length} open conditions`}` : 'Ready to calculate', open.length ? 'open' : 'good');
}
/** A confirmed assumption makes a new request, which keeps the one that it was derived from. */
function assume({ field, relation }, request) {
  const { based_on, ...base } = structuredClone(request); form.fill({ ...base, [field]: [...(base[field] ?? []), relation], based_on: base }); calculate();
}

// ---- calculations ----
function start(kind, title, text) {
  if (state.running) stop(state.running);
  const c = { kind, title, text, number: ++state.number, status: 'queued', progress: '', message: '', seconds: 0, record: {}, ended: false, id: null };
  state.list.push(c); state.running = c; $('#results').setAttribute('aria-busy', 'true'); c.reveal = setTimeout(show, 900, c); if (state.shown) document.body.classList.add('stale'); buttons(); tell(); return c;
}
async function run(c, body) {
  const task = c.kind === 'replay' ? 'replay' : 'calculate';
  try {
    c.id = await service.submit(task, body); if (c.stopped) service.cancel(c.id);
    for await (const x of service.follow(c.id)) {
      for (const [name, value] of x.parts) name === 'replay' ? c.replay = value : service.assemble(c.record, name, value);
      Object.assign(c, { status: x.status, progress: x.progress, message: x.message, seconds: x.seconds, issues: x.issues }); if (x.status === 'running') c.began ??= Date.now(); tell(); if (state.shown === c) results.show(c);
    }
  } catch (e) { c.status = 'failed'; c.message = e.message; c.issues = e.issues; }
  c.ended = true; clearTimeout(c.reveal); if (c.status !== 'invalid') state.last = c; if (state.running === c) { state.running = null; $('#results').removeAttribute('aria-busy'); } buttons(); tell();
  const nothing = !c.record.request; if (nothing) state.list = state.list.filter(x => x !== c);
  return !nothing;
}
async function calculate() {
  const request = form.request(), text = JSON.stringify(request); if (state.wrong === text && form.press()) { judge('Correct the marked fields first', 'bad'); return; }          // messages about an older text say nothing
  const c = start('calculate', request.title, text); alarm('');
  if (await run(c, text)) { if (state.list.at(-1) === c || state.shown === c) show(c); return; }
  if (state.shown === c) show(state.list.at(-1)); else stale(); if (state.text !== text) return;
  if (c.issues?.length) { form.pressed = true; wrong(c.issues); form.press(); } else if (c.status !== 'cancelled') alarm(c.message);
}
function stop(c) { c.stopped = true; if (c.id) service.cancel(c.id); }
/** Open a saved archive, record or request. It is calculated again, and the results are compared with the saved ones. */
async function open(file) {
  if (file.size > (state.limits?.file_bytes ?? 32e6)) { alarm('The file is too long for the calculator.'); return; }
  const c = start('replay', file.name, null); alarm('');
  if (!await run(c, file)) { alarm(`${file.name} cannot be opened. ${c.issues?.map(x => (x.field ? `${x.field}: ` : '') + x.message).join(' ') || c.message}`); if (state.shown === c) show(state.list.at(-1)); else stale(); return; }
  if (state.list.at(-1) !== c) return;
  const { request, previous_request } = c.record; $('#example').value = ''; note(null); form.fill(previous_request ? { ...request, based_on: previous_request } : request); c.text = state.text; show(c); tell();
}
function show(c) { state.shown = c ?? null; if (c) results.show(c); else $('#results').replaceChildren(); stale(); }
function buttons() { $('#stop').hidden = !state.running; }
/** Say so if the shown results do not belong to the request in the form. */
function stale() {
  const c = state.shown, changed = c && c.text !== null && c.text !== state.text, running = state.running && state.running !== c; document.body.classList.toggle('stale', !!(changed || running));
  $('#stale').replaceChildren(...!changed && !running ? [] : [el('p', {}, running ? `These are the results of calculation ${c?.number ?? ''}. A new one is running.` : `These are the results of calculation ${c.number}. The form has changed since then.`),
    running ? '' : el('button.small', { type: 'button', onclick: () => { const { request, previous_request } = c.record; form.fill(previous_request ? { ...request, based_on: previous_request } : request); c.text = state.text; stale(); tell(); } }, 'Return to its request')]);
  const list = $('#history'); list.replaceChildren(...state.list.filter(x => x.record.request).map(x => el('option', { value: String(x.number) }, `${x.number}. ${x.record.request.title || x.title || 'Untitled'}${x.status === 'finished' ? '' : ` (${x.ended ? 'stopped' : 'running'})`}`))); if (c) list.value = String(c.number); $('#earlier').hidden = list.options.length < 2;
}

// ---- examples and files ----
function note(preset) { $('#note').textContent = preset?.note ?? ''; }
function example(name) {
  const kind = /^blank-(.+)$/.exec(name)?.[1], preset = state.presets.find(p => p.name === name); note(preset); $('#example').value = name;
  if (kind) { form.fill(blank(kind)); form.host.querySelector('[data-field="components.0"], [data-field="rates.0"]')?.focus(); } else if (preset) { form.fill(preset.request); calculate(); }
}
$('#problem').addEventListener('submit', e => { e.preventDefault(); calculate(); });
$('#stop').addEventListener('click', () => state.running && stop(state.running));
$('#example').addEventListener('change', e => example(e.target.value));
$('#history').addEventListener('change', e => show(state.list.find(c => String(c.number) === e.target.value)));
$('#open').addEventListener('click', () => $('#file').click());
$('#file').addEventListener('change', e => { const f = e.target.files[0]; e.target.value = ''; if (f) open(f); });
$('#notation-open').addEventListener('click', () => $('#notation').showModal());
$('#edit').addEventListener('click', () => { const on = document.body.classList.toggle('editing'); $('#edit').setAttribute('aria-expanded', String(on)); });
addEventListener('dragover', e => e.preventDefault()); addEventListener('drop', e => { e.preventDefault(); const f = e.dataTransfer?.files[0]; if (f) open(f); });

/** Show the state of the calculation processes until they are ready. */
async function watch() {
  for (;;) {
    let x; try { x = await service.info(); } catch { x = { state: 'unavailable' }; }
    state.limits = x.limits ?? state.limits; $('#engine').textContent = { starting: 'Starting the calculation processes', ready: 'Ready', unavailable: 'Not available' }[x.state]; $('#engine').dataset.state = x.state;
    await new Promise(done => setTimeout(done, x.state === 'ready' ? 20_000 : 1000));
  }
}
try {
  state.presets = await service.connect(); const groups = [...new Set(state.presets.map(p => p.group))];
  $('#example').replaceChildren(el('option', { value: '', hidden: true }, 'A saved file'), ...groups.map(g => el('optgroup', { label: g }, state.presets.filter(p => p.group === g).map(p => el('option', { value: p.name }, p.title)))), el('optgroup', { label: 'Empty form' }, [['curve', 'Curve'], ['surface', 'Surface'], ['equations', 'Equations']].map(([k, n]) => el('option', { value: `blank-${k}` }, `Empty form for ${n === 'Equations' ? 'equations' : `a ${n.toLowerCase()}`}`))));
  const wish = new URLSearchParams(location.search).get('example'); example([...$('#example').options].some(o => o.value === wish && wish) ? wish : 'cylinder'); watch();
} catch (e) { alarm(e.message); say('Not connected', 'bad'); }
