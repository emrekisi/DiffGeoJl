// The form. It holds a draft with all fields as they were typed and turns it into a request, which is
// data in the format of the service. Nothing is calculated here, and only the service checks the texts.
import { el, icon } from './formula.js';

const SCHEMA = 'DiffGeoJl.request.1', SOLVER = { to: '', steps: '32', method: 'Tsit5', abstol: '1e-10', reltol: '1e-10', max_steps: '10000' };
export const QUANTITIES = {
  curve: [['velocity', 'Velocity'], ['acceleration', 'Acceleration'], ['third_derivative', 'Third derivative'], ['speed', 'Speed'], ['curvature', 'Curvature'], ['torsion', 'Torsion'], ['tangent', 'Unit tangent'], ['principal_normal', 'Principal normal'], ['binormal', 'Binormal'], ['identities', 'Checked identities']],
  surface: [['partial_derivatives', 'Partial derivatives'], ['metric', 'First fundamental form'], ['metric_determinant', 'Its determinant'], ['area_density', 'Area density'], ['unit_normal', 'Unit normal'], ['second_form', 'Second fundamental form'], ['shape_operator', 'Shape operator'], ['gaussian_curvature', 'Gaussian curvature'], ['metric_curvature', 'Gaussian curvature from the metric'],
    ['mean_curvature', 'Mean curvature'], ['mean_curvature_vector', 'Mean curvature vector'], ['principal_curvatures', 'Principal curvatures'], ['christoffel', 'Christoffel symbols'], ['identities', 'Checked identities']],
  equations: [['exact_solution', 'Exact solution, if the equation is linear in one unknown']],
};
const NAMES = { curve: ['t'], surface: ['u', 'v'], equations: ['t', 'y'] };
/** An empty request. */
export function blank(kind) {
  const domain = NAMES[kind].map(parameter => ({ parameter, lower: '-inf', upper: 'inf', lower_open: true, upper_open: true })), base = { schema: SCHEMA, kind, title: '', parameters: NAMES[kind], domain, points: [] };
  return kind === 'equations' ? { ...base, rates: [''], initial: ['', ''], run: { ...SOLVER } } : { ...base, components: ['', '', ''], figure: { nodes: NAMES[kind].map(() => kind === 'curve' ? 201 : 41) } };
}

const bounds = (x, open) => ({ lower: x?.lower === '-inf' ? '' : x?.lower ?? '', upper: x?.upper === 'inf' ? '' : x?.upper ?? '', lower_open: x?.lower_open ?? open, upper_open: x?.upper_open ?? open });
const solver = x => ({ on: !!x, ...SOLVER, ...Object.fromEntries(Object.entries(x ?? {}).map(([k, v]) => [k, String(v)])) });
/** The draft of a request, with a text for every field and all optional parts. */
function draftOf(r) {
  const n = r.parameters.length, texts = (xs, m) => Array.from({ length: m }, (_, k) => xs?.[k] ?? ''), g = r.geodesic;
  return {
    kind: r.kind, title: r.title ?? '', parameters: r.parameters.map((name, k) => ({ name, ...bounds(r.domain?.[k], true) })), components: [...(r.components ?? [])], rates: [...(r.rates ?? [])], initial: texts(r.initial, n),
    constants: (r.constants ?? []).map(name => ({ name, value: Object.hasOwn(r.values ?? {}, name) ? r.values[name] : '' })), assumptions: [...(r.assumptions ?? [])], joint: [...(r.joint ?? [])], torsion: r.torsion ?? 'DoCarmo2016', normal: r.normal ?? 'ordered',
    quantities: new Set(r.quantities ?? QUANTITIES[r.kind].map(q => q[0])), arc: { on: !!r.arc, from: r.arc?.from ?? '0', to: r.arc?.to ?? '' }, points: (r.points ?? []).map(p => [...p]),
    figure: { on: !!r.figure, range: r.parameters.map((_, k) => bounds(r.figure?.range?.[k], false)), nodes: r.parameters.map((_, k) => { const x = r.figure?.nodes?.[k]; return Array.isArray(x) ? x.join(', ') : String(x ?? (n === 1 ? 201 : 41)); }) },
    geodesic: { on: !!g, parameter: g?.parameter ?? 't', start: g?.start ?? '0', at: texts(g?.at, 2), velocity: texts(g?.velocity, 2), proposed: texts(g?.proposed, 2), check: bounds(g?.proposed_on, false), follow: [...(g?.follow ?? [])], development: texts(g?.development, 3), run: solver(g ? g.run : SOLVER) },
    proposed: texts(r.proposed, n - 1), check: bounds(r.proposed_on, false), follow: [...(r.follow ?? [])], run: solver(r.run), based_on: r.based_on ?? null,
  };
}

const plus = (x, n) => /^-?\d{1,9}$/.test(x) ? String(Number(x) + n) : `${x} ${n < 0 ? '-' : '+'} ${Math.abs(n)}`;
/** The range of a figure as it is sent. An empty end takes the end of the domain, and an infinite domain is cut off, since a figure needs a finite range. */
function covered(range, domain) {
  const [lo, hi, a, b] = [range.lower, range.upper, domain.lower, domain.upper].map(x => x.trim());
  return { lower: lo || a || (hi || b ? plus(hi || b, -4) : '-2'), upper: hi || b || (lo || a ? plus(lo || a, 4) : '2'), lower_open: lo ? range.lower_open : a ? domain.lower_open : false, upper_open: hi ? range.upper_open : b ? domain.upper_open : false };
}
const whole = s => /^\d{1,9}$/.test(s.trim()) ? Number(s) : s.trim();
/** The request of a draft, and for each field of the request the field of the form that it came from. */
function requestOf(d) {
  const places = new Map(), kept = (name, list, empty = x => !x.trim()) => { let n = 0; return list.filter((x, k) => { if (empty(x)) return false; places.set(`${name}.${n++}`, `${name}.${k}`); return true; }); };
  const interval = x => ({ lower: x.lower.trim() || '-inf', upper: x.upper.trim() || 'inf', lower_open: x.lower_open, upper_open: x.upper_open }), given = x => x.lower.trim() || x.upper.trim() ? interval(x) : null;
  const run = x => x.on ? { to: x.to, steps: whole(x.steps), method: x.method, abstol: x.abstol, reltol: x.reltol, max_steps: whole(x.max_steps) } : null;
  const constants = kept('constants', d.constants, c => !c.name.trim() && !c.value.trim()), parameters = d.parameters.map(p => p.name.trim());
  constants.forEach((c, k) => places.set(`values.${c.name.trim()}`, `values.${places.get(`constants.${k}`).split('.')[1]}`));
  const r = { schema: SCHEMA, kind: d.kind, title: d.title.trim(), parameters, domain: d.parameters.map((p, k) => ({ parameter: parameters[k], ...interval(p) })), constants: constants.map(c => c.name.trim()),
    values: Object.fromEntries(constants.filter(c => c.value.trim()).map(c => [c.name.trim(), c.value.trim()])), assumptions: kept('assumptions', d.assumptions), joint: kept('joint', d.joint), quantities: QUANTITIES[d.kind].map(q => q[0]).filter(q => d.quantities.has(q)) };
  if (d.kind === 'equations') Object.assign(r, { rates: d.rates, initial: d.initial, proposed: d.proposed.every(x => !x.trim()) ? [] : d.proposed, proposed_on: given(d.check), follow: kept('follow', d.follow), run: run(d.run) });
  else {
    const f = d.figure, nodes = s => s.includes(',') ? s.split(',').map(x => x.trim()) : whole(s);
    Object.assign(r, { components: d.components, points: kept('points', d.points, p => p.every(x => !x.trim())), figure: f.on ? { range: f.range.map((x, k) => { const p = d.parameters[k]; return f.nodes[k].includes(',') || !given(x) && p.lower.trim() && p.upper.trim() ? null : covered(x, p); }), nodes: f.nodes.map(nodes) } : null });
  }
  if (d.kind === 'curve') Object.assign(r, { torsion: d.torsion, arc: d.arc.on ? { from: d.arc.from, to: d.arc.to } : null });
  if (d.kind === 'surface') {
    const g = d.geodesic; r.normal = d.normal;
    r.geodesic = g.on ? { parameter: g.parameter, start: g.start, at: g.at, velocity: g.velocity, proposed: g.proposed.every(x => !x.trim()) ? [] : g.proposed, proposed_on: given(g.check), follow: kept('geodesic.follow', g.follow), development: g.development.every(x => !x.trim()) ? [] : g.development, run: run(g.run) } : null;
  }
  if (d.based_on) r.based_on = d.based_on;
  return { request: r, places };
}

export class Form {
  /** `changed()` is called after every change of the draft. */
  constructor(host, { changed }) { this.host = host; this.changed = changed; this.reading = el('div', { id: 'reading' }); this.open = new Set(); this.stash = {}; this.issues = []; this.touched = new Set(); this.fill(blank('surface'), true); }
  fill(request, quiet = false) { this.draft = draftOf(request); this.stash = {}; this.touched.clear(); this.pressed = false; this.issues = []; this.render(); if (!quiet) this.changed(); }
  request() { const { request, places } = requestOf(this.draft); this.places = places; return request; }
  switch(kind) { if (kind === this.draft.kind) return; this.stash[this.draft.kind] = this.draft; this.draft = this.stash[kind] ?? draftOf(blank(kind)); this.issues = []; this.touched.clear(); this.pressed = false; this.render(); this.changed(); }
  /** Change the draft in a way that adds or removes fields. */
  restructure(change, focus) { change(); this.issues = []; this.render(); if (focus) this.host.querySelector(`[data-field="${focus}"]`)?.focus(); this.changed(); }

  // ---- parts of the form ----
  text(field, at, key, name, { placeholder = '', small = false, words = false } = {}) {
    const x = el('input', { type: 'text', value: at[key], 'data-field': field, spellcheck: 'false', autocapitalize: 'off', autocomplete: 'off', inputmode: small === 'number' ? 'numeric' : null, dataset: words ? { words: '' } : {},
      oninput: e => { at[key] = e.target.value; this.touched.add(field); this.touch(); } });
    this.live(name, s => x.setAttribute('aria-label', s)); this.live(placeholder, s => { x.placeholder = s; }); return x;
  }
  touch() { this.renewals.forEach(f => f()); this.changed(); }
  /** Words that depend on the names in the draft. They are renewed after every change. */
  live(words, show) { const f = () => show(typeof words === 'function' ? words() : words); f(); if (typeof words === 'function') this.renewals.push(f); }
  select(field, at, key, name, options) {
    const s = el('select', { 'data-field': field, 'aria-label': name, onchange: e => { at[key] = e.target.value; this.touch(); } }, options.map(([value, text]) => el('option', { value }, text))); s.value = at[key]; return s;
  }
  switchOf(at, key, words, focus) { return el('label.switch', {}, el('input', { type: 'checkbox', checked: at[key], onchange: e => this.restructure(() => { at[key] = e.target.checked; }, focus && e.target.checked ? focus : null) }), words); }
  /** A bound that belongs to the interval or not. */
  sign(at, end, name, used) {
    const key = `${end}_open`, b = el('button.sign', { type: 'button', title: 'Include or exclude this end', onclick: () => { at[key] = !at[key]; this.touch(); } });
    this.live(() => (used ? used() : at)[key], out => { b.textContent = out ? '<' : '≤'; b.setAttribute('aria-label', `The ${end} bound of ${name()} is ${out ? 'excluded' : 'included'}`); b.disabled = !!used && !at[end].trim(); }); return b;
  }
  /** Two bounds. `used` gives the interval that is taken where a bound is empty. */
  between(field, at, name, middle, used) {
    const bound = end => this.text(`${field}.${end}`, at, end, () => `${end === 'lower' ? 'Lower' : 'Upper'} bound of ${name()}`, { placeholder: used ? () => used()[end] : end === 'lower' ? '−∞' : '∞' });
    return el('div.interval', { 'data-field': field }, bound('lower'), this.sign(at, 'lower', name, used), middle, this.sign(at, 'upper', name, used), bound('upper'));
  }
  line(before, ...fields) { const s = el('span.before'); this.live(before, x => s.replaceChildren(x)); return el('div.line', {}, s, ...fields); }
  words(before, ...fields) { return el('div.line', {}, el('span.equals', {}, before), ...fields); }
  /** A symbol between two bounds. */
  middle(name) { const s = el('span.name'); this.live(name, x => s.replaceChildren(x)); return s; }
  remove(name, action) { const b = el('button.remove', { type: 'button', onclick: action }, icon('close')); this.live(name, s => { b.title = `Remove ${s}`; b.setAttribute('aria-label', b.title); }); return b; }
  add(words, action) { return el('button.add', { type: 'button', onclick: action }, icon('plus'), words); }
  hint(...words) { return el('p.hint', {}, ...words); }
  section(title, ...children) { return el('fieldset', {}, el('legend', {}, title), ...children); }
  group(id, title, words, ...children) {
    const state = el('span.state'); this.live(words, x => state.replaceChildren(...[x].flat()));
    return el('details', { open: this.open.has(id), dataset: { group: id }, ontoggle: e => { e.target.open ? this.open.add(id) : this.open.delete(id); } }, el('summary', {}, el('span', {}, title), state), el('div.group', {}, ...children));
  }
  /** A list of texts of any length. */
  list(field, list, name, add, options) {
    return [...list.map((_, k) => el('div.line', {}, this.text(`${field}.${k}`, list, k, `${name} ${k + 1}`, options), this.remove(`${name.toLowerCase()} ${k + 1}`, () => this.restructure(() => list.splice(k, 1))))), this.add(add, () => this.restructure(() => list.push(''), `${field}.${list.length}`))];
  }

  render() {
    const d = this.draft, focused = document.activeElement?.dataset?.field; this.renewals = [];
    const on = Object.fromEntries([['curve', 'the parameter', 't != 0'], ['surface', 'the parameters', 'u^2 + v^2 < 1'], ['equations', 'the unknowns', 'y > 0']].map(([kind, what, placeholder]) => [kind, [`On ${what}, such as ${placeholder}`, { placeholder }]])), part = d.kind === 'curve' ? this.curve() : d.kind === 'surface' ? this.surface() : this.system();
    this.host.replaceChildren(
      el('div.kinds', { role: 'group', 'aria-label': 'Kind of problem' }, [['curve', 'Curve'], ['surface', 'Surface'], ['equations', 'Equations']].map(([k, name]) => el('button', { type: 'button', 'aria-pressed': String(k === d.kind), onclick: () => { this.switch(k); this.host.querySelector('.kinds [aria-pressed=true]').focus(); } }, name))),
      el('label.titled', {}, 'Title', this.text('title', d, 'title', 'Title', { placeholder: 'Optional', words: true })),
      ...part.main, this.section('Constants',
        ...d.constants.map((c, k) => this.line('', this.text(`constants.${k}`, c, 'name', `Name of constant ${k + 1}`, { placeholder: 'R' }), el('span.equals', {}, '='), this.text(`values.${k}`, c, 'value', () => `Value of ${c.name || `constant ${k + 1}`}`, { placeholder: 'value' }), this.remove(() => `the constant ${c.name || k + 1}`, () => this.restructure(() => d.constants.splice(k, 1))))),
        this.add('Add a constant', () => this.restructure(() => d.constants.push({ name: '', value: '' }), `constants.${d.constants.length}`)), d.constants.length ? this.hint('Formulas keep the name. The value is used in figures, tables and numerical solutions only.') : null),
      this.section('Assumptions', ...this.list('assumptions', d.assumptions, 'Assumption on constants', 'On constants, such as R > 0', { placeholder: 'R > 0' }), ...this.list('joint', d.joint, 'Relation between parameters', ...on[d.kind])),
      this.reading, ...part.groups);
    if (focused) this.host.querySelector(`[data-field="${focused}"]`)?.focus();
    this.mark();
  }
  domain(name) {
    const d = this.draft;
    return d.parameters.map((p, k) => this.between(`domain.${k}`, p, () => p.name || `${name} ${k + 1}`, this.text(`parameters.${k}`, p, 'name', `Name of ${name} ${k + 1}`)));
  }
  components() {
    const d = this.draft; return el('div.aligned', {}, d.components.map((_, k) => this.line('xyz'[k], this.text(`components.${k}`, d.components, k, `Component ${'xyz'[k]}`), d.kind === 'curve' && k === 2 ? this.remove('the component z', () => this.restructure(() => d.components.pop())) : null)));
  }
  points() {
    const d = this.draft, n = d.parameters.length, names = d.parameters.map(p => p.name || '?');
    return this.group('points', 'Exact points', () => d.points.length ? `${d.points.length}` : 'none', ...d.points.map((p, k) => el('div.line', { 'data-field': `points.${k}` }, el('span.before', {}, `P${k + 1}`), names.map((name, j) => this.text(`points.${k}.${j}`, p, j, () => `${d.parameters[j].name || '?'} at point ${k + 1}`, { placeholder: name })), this.remove(`the point P${k + 1}`, () => this.restructure(() => d.points.splice(k, 1))))),
      this.add('Add a point', () => this.restructure(() => d.points.push(Array(n).fill('')), `points.${d.points.length}.0`)), this.hint('All requested quantities are evaluated here exactly, also on or beyond the edge of the domain.'));
  }
  quantities() {
    const d = this.draft, all = QUANTITIES[d.kind];
    return this.group('quantities', 'Quantities', () => d.quantities.size === all.length ? 'all' : `${d.quantities.size} of ${all.length}`, el('div.checks', { 'data-field': 'quantities' }, all.map(([id, name]) => el('label', {}, el('input', { type: 'checkbox', checked: d.quantities.has(id), onchange: e => { e.target.checked ? d.quantities.add(id) : d.quantities.delete(id); this.touch(); } }), name))));
  }
  figure() {
    const f = this.draft.figure, names = this.draft.parameters.map(p => () => p.name || '?');
    return this.group('figure', 'Figure and samples', () => f.on ? `${f.nodes.map(s => s.includes(',') ? s.split(',').length : s).join(' × ')} nodes` : 'none', this.switchOf(f, 'on', 'Draw figures and tabulate samples'), f.on ? [
      ...names.flatMap((name, k) => [this.between(`figure.range.${k}`, f.range[k], () => `the range of ${name()}`, this.middle(name), () => covered(f.range[k], this.draft.parameters[k])), el('label.titled.short', {}, names.length > 1 ? `Nodes, direction ${k + 1}` : 'Nodes', this.text(`figure.nodes.${k}`, f.nodes, k, () => `Nodes for ${name()}`))]),
      this.hint('An empty end takes the value in grey. Nodes are a number, or exact values separated by commas.')] : null);
  }
  solver(field, r) {
    return [this.words('until', this.text(`${field}.to`, r, 'to', 'Final value', { placeholder: '2*pi' }), el('span.equals', {}, 'in'), this.text(`${field}.steps`, r, 'steps', 'Number of equal output steps', { small: 'number' }), el('span.equals', {}, 'steps')),
      el('label.titled.short', {}, 'Method', this.select(`${field}.method`, r, 'method', 'Method', [['Tsit5', 'Tsit5, order 5'], ['Vern9', 'Vern9, order 9']])), el('label.titled.short', {}, 'Absolute tolerance', this.text(`${field}.abstol`, r, 'abstol', 'Absolute tolerance')),
      el('label.titled.short', {}, 'Relative tolerance', this.text(`${field}.reltol`, r, 'reltol', 'Relative tolerance')), el('label.titled.short', {}, 'Largest number of steps', this.text(`${field}.max_steps`, r, 'max_steps', 'Largest number of trial steps of the solver', { small: 'number' }))];
  }
  curve() {
    const d = this.draft;
    return { main: [this.section('Parameter', ...this.domain('the parameter')), this.section('Curve', this.components(), d.components.length === 2 ? this.add('Add the component z', () => this.restructure(() => d.components.push(''), 'components.2')) : null)],
      groups: [this.group('convention', 'Sign of the torsion', () => d.torsion === 'C3' ? 'dB/ds = −τN' : 'dB/ds = τN', this.select('torsion', d, 'torsion', 'Sign of the torsion', [['DoCarmo2016', 'dB/ds = τN, do Carmo 2016'], ['C3', 'dB/ds = −τN, convention C3']])), this.quantities(), this.points(),
        this.group('arc', 'Arc length', () => d.arc.on ? 'on' : 'none', this.switchOf(d.arc, 'on', 'Calculate the arc length', 'arc.from'), d.arc.on ? [this.words('from', this.text('arc.from', d.arc, 'from', 'Start of the arc'), el('span.equals', {}, 'to'), this.text('arc.to', d.arc, 'to', 'End of the arc')), this.hint('Without an end only the arc length as a function is calculated.')] : null), this.figure()] };
  }
  surface() {
    const d = this.draft, g = d.geodesic, [u, v] = d.parameters.map(p => () => p.name || '?'), t = () => g.parameter || 't', product = () => ['X', el('sub', {}, u()), ' × X', el('sub', {}, v())];
    const pair = (field, list, names, title) => el('div.aligned', {}, names.map((name, k) => this.line(name, this.text(`${field}.${k}`, list, k, () => `${title}: ${typeof name === 'function' ? name() : name}`))));
    return { main: [this.section('Parameters', ...this.domain('parameter')), this.section('Surface patch', this.components())],
      groups: [this.group('convention', 'Unit normal', () => d.normal === 'reversed' ? ['−', product()] : product(), this.select('normal', d, 'normal', 'Direction of the unit normal', [['ordered', 'In the order of the parameters'], ['reversed', 'Reversed']]), this.hint('The direction follows from the order of the parameters. It says nothing about inside or outside.')), this.quantities(), this.points(),
        this.group('geodesic', 'Geodesic', () => g.on ? 'on' : 'none', this.switchOf(g, 'on', 'Follow a geodesic', 'geodesic.at.0'), g.on ? [
          el('label.titled.short', {}, 'Parameter of the geodesic', this.text('geodesic.parameter', g, 'parameter', 'Parameter of the geodesic')), el('label.titled.short', {}, 'Its value at the start', this.text('geodesic.start', g, 'start', () => `Start value of ${t()}`)),
          el('h4', {}, 'Start point'), pair('geodesic.at', g.at, [u, v], 'Start point'), el('h4', {}, 'Velocity in coordinates'), pair('geodesic.velocity', g.velocity, [() => `d${u()}`, () => `d${v()}`], 'Velocity'),
          this.switchOf(g.run, 'on', 'Solve numerically', 'geodesic.run.to'), g.run.on ? this.solver('geodesic.run', g.run) : null,
          el('h4', {}, 'Proposed solution, checked exactly'), pair('geodesic.proposed', g.proposed, [() => `${u()}(${t()})`, () => `${v()}(${t()})`], 'Proposed solution'), this.between('geodesic.proposed_on', g.check, () => 'the interval of the check', this.middle(t)),
          el('h4', {}, 'Expressions to follow along the solution'), ...this.list('geodesic.follow', g.follow, 'Expression', 'Add an expression', { placeholder: `${u()}^2 + ${v()}^2` }), el('h4', {}, 'Second patch with the same metric'), pair('geodesic.development', g.development, ['x', 'y', 'z'], 'Second patch'), this.hint('If both metrics are proved to agree, the image of the geodesic is drawn there.')] : null), this.figure()] };
  }
  system() {
    const d = this.draft, t = () => d.parameters[0].name || 't', ys = d.parameters.slice(1), drop = k => this.restructure(() => { d.parameters.splice(k + 1, 1); d.rates.splice(k, 1); d.initial.splice(k + 1, 1); d.proposed.splice(k, 1); });
    return { main: [this.section('Independent variable and unknowns', ...this.domain('variable').map((row, k) => k > 0 && ys.length > 1 ? el('div.line', {}, row, this.remove(() => `the unknown ${ys[k - 1].name || k}`, () => drop(k - 1))) : row), ys.length < 6 ? this.add('Add an unknown', () => this.restructure(() => { d.parameters.push({ name: '', ...bounds(null, true) }); d.rates.push(''); d.initial.push(''); d.proposed.push(''); }, `parameters.${d.parameters.length}`)) : null),
      this.section('First-order equations', el('div.aligned', {}, ys.map((y, k) => this.line(() => `${y.name || '?'}′`, this.text(`rates.${k}`, d.rates, k, () => `Derivative of ${y.name || `unknown ${k + 1}`}`))))),
      this.section('Initial values', el('div.aligned', {}, d.parameters.map((p, k) => this.line(() => k ? `${p.name || '?'}(${d.initial[0].trim().length > 8 ? '…' : d.initial[0].trim() || `${t()}₀`})` : t(), this.text(`initial.${k}`, d.initial, k, () => k ? `Initial value of ${p.name || `unknown ${k}`}` : `Start value of ${t()}`)))))],
      groups: [this.group('run', 'Numerical solution', () => d.run.on ? 'on' : 'none', this.switchOf(d.run, 'on', 'Solve numerically', 'run.to'), d.run.on ? this.solver('run', d.run) : null, el('h4', {}, 'Expressions to follow along the solution'), ...this.list('follow', d.follow, 'Expression', 'Add an expression', { placeholder: 'y^2' })),
        this.group('proposed', 'Proposed solution', () => d.proposed.some(x => x.trim()) ? 'on' : 'none', el('div.aligned', {}, ys.map((y, k) => this.line(() => `${y.name || '?'}(${t()})`, this.text(`proposed.${k}`, d.proposed, k, () => `Proposed function for ${y.name || `unknown ${k + 1}`}`)))), this.between('proposed_on', d.check, () => 'the interval of the check', this.middle(t)), this.hint('The functions are substituted and checked by exact algebra.')), this.quantities()] };
  }

  // ---- problems ----
  /** The field of the form that belongs to a field of the request. */
  locate(field) {
    for (let name = this.places?.get(field) ?? field; name; name = name.includes('.') ? name.slice(0, name.lastIndexOf('.')) : '') { const x = this.host.querySelector(`[data-field="${CSS.escape(name)}"]`); if (x) return x; }
    return null;
  }
  /** Show what the service found wrong. An empty field that nobody has touched is left alone until the reader asks for a calculation. */
  report(issues) { this.issues = issues; this.mark(); return this.issues.filter(x => !this.waiting(x)); }
  waiting(issue) { const x = this.locate(issue.field); return !this.pressed && x?.tagName === 'INPUT' && !x.value.trim() && !this.touched.has(x.dataset.field); }
  mark() {
    this.host.querySelectorAll('.problem').forEach(x => x.remove()); this.host.querySelectorAll('[aria-invalid]').forEach(x => { x.removeAttribute('aria-invalid'); x.removeAttribute('aria-describedby'); });
    this.issues.forEach((issue, k) => {
      const x = this.locate(issue.field); if (!x || this.waiting(issue)) return;
      const box = x.closest('.line, .interval, .titled, .group, fieldset') ?? x, id = `problem-${k}`; x.setAttribute('aria-invalid', 'true'); x.setAttribute('aria-describedby', id); let last = box; while (last.nextElementSibling?.classList.contains('problem')) last = last.nextElementSibling;
      last.after(el('p.problem', { id }, issue.message)); const group = x.closest('details'); if (group && !group.open) group.open = true;
    });
  }
  /** Ask for all fields and go to the first problem. */
  press() { this.pressed = true; this.mark(); const x = this.host.querySelector('[aria-invalid]'); (x?.matches('input, select') ? x : x?.querySelector('input, select'))?.focus(); return !!x; }
}
