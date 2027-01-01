// The results of one calculation. Everything on this page comes from its record, and every result stands
// with its status and conditions.
import { el, formula, icon, label, plain } from './formula.js';
import { drawKey, keyWidth, numberText, Viewer } from './viewer.js';

const GOOD = 'good', OPEN = 'open', BAD = 'bad', GIVEN = 'given';
const WORDS = {
  valid_on_domain: [GOOD, 'holds on the whole domain'], conditional: [OPEN, 'holds under open conditions'], undefined: [BAD, 'not defined'], not_established: [BAD, 'not established'], proved: [GOOD, 'proved'], unresolved: [OPEN, 'not decided'], assumed: [GIVEN, 'assumed'], contradicted: [BAD, 'fails'],
  verified: [GOOD, 'verified'], refuted: [BAD, 'refuted'], unsupported: [OPEN, 'no closed form supported'], zero: [GOOD, 'zero'], nonzero: [BAD, 'not zero'], valid: [GOOD, 'valid'], outside_domain: [BAD, 'outside the domain'], undecided: [OPEN, 'not decided'], invalid_point: [BAD, 'invalid point'], numerically_unresolved: [OPEN, 'not resolved in Float64'],
  at_exit: [OPEN, 'at the exit'], not_reached: [BAD, 'not reached'], completed: [GOOD, 'end reached'], chart_exit: [OPEN, 'left the chart'], unresolved_exit: [OPEN, 'exit not resolved'], step_budget: [OPEN, 'step limit reached'], interrupted: [OPEN, 'interrupted'], failed: [BAD, 'stopped'],
};
const TABS = { surface: 'Surface', domain_K: 'K over the domain', domain_H: 'H over the domain', development: 'Development', curve: 'Curve', curvature: 'Curvature', torsion: 'Torsion', solution: 'Solution', phase: 'Phase plane' };
const COLORS = { K: 'Gaussian curvature K', H: 'Mean curvature H', curvature: 'Curvature κ', torsion: 'Torsion τ' };
const words = s => WORDS[s] ?? [OPEN, String(s).replaceAll('_', ' ')];
const status = (s, text) => el(`span.status.${words(s)[0]}`, {}, text ?? words(s)[1]);
const sentence = s => { s = s.trim(); return s ? s[0].toUpperCase() + s.slice(1) + (/[.!?]$/.test(s) ? '' : '.') : ''; };
const wide = (...children) => el('div.scroll', { tabindex: '0', role: 'group', 'aria-label': 'Formula' }, ...children);
/** A formula inside of a sentence. A long one gets a line of its own, which can be scrolled. */
const inline = x => x.text.length > 70 ? el('span.long', { tabindex: '0', role: 'group', 'aria-label': 'Formula' }, formula(x)) : formula(x);
const number = x => typeof x === 'number' ? numberText(x, 8) : x === null || x === undefined ? '' : String(x);
/** An exact number of a table with π in the numerator. */
const exact = s => String(s).replace(/^(-?)(\d+)(?:\/(\d+))?\*pi$/, (_, sign, a, b) => `${sign}${a === '1' ? '' : a}π${b ? `/${b}` : ''}`).replace(/^(-?)pi$/, '$1π').replaceAll('-', '−');
const count = (n, one, many = `${one}s`) => `${n} ${n === 1 ? one : many}`;

export class Results {
  /** `actions` holds assume(condition), download(name, view), load(calculation). */
  constructor(host, actions) { this.host = host; this.actions = actions; this.parts = {}; this.memory = new Map(); }

  show(c) {
    if (this.shown !== c) { this.viewer?.close(); this.viewer = null; this.shown = c; this.parts = {}; this.host.replaceChildren(); }
    const r = c.record, x = r.results ?? {}, done = c.ended;
    this.section('head', [c.status, c.seconds, r.interpretation, c.progress, done], () => this.head(c));
    this.section('replay', [c.replay], () => c.replay && this.replay(c.replay));
    this.section('figures', [!r.figures, done && !r.figures], () => this.figures(c)); this.renewTabs?.();
    this.section('quantities', [(x.quantities ?? []).length], () => x.quantities && this.titled('exact', 'Exact results', this.quantities(x.quantities)));
    this.section('geodesic', [x.geodesic, x.development, (x.checks ?? []).length], () => (x.geodesic || x.checks) && this.titled('geodesic', x.geodesic ? 'Geodesic equations' : 'Proposed solution', this.geodesic(x)));
    this.section('solution', [x.exact_solution], () => x.exact_solution && this.titled('solution', 'Exact solution', this.solution(x.exact_solution)));
    this.section('run', [x.run, (x.comparisons ?? []).length], () => x.run && this.titled('run', 'Numerical solution', this.run(x.run, x.comparisons ?? [])));
    this.section('points', [(x.points ?? []).length], () => x.points && this.titled('points', 'Exact points', x.points.map(p => this.point(p, r))));
    this.section('tables', [(r.tables ?? []).length, done], () => r.tables && this.titled('values', 'Tables', this.tables(c)));
    this.section('files', [done, (r.tables ?? []).length, (r.figures ?? []).length], () => done && r.digest && this.titled('files', 'Files and reproduction', this.files(c)));
    this.links();
  }
  /** Build a section again only if its data have changed. The rest of the page keeps its state. */
  section(name, data, build) {
    const old = this.parts[name]; if (old && old.data.length === data.length && old.data.every((x, k) => x === data[k])) return;
    const node = build() || el('div', { hidden: true }); this.parts[name] = { data, node }; old ? old.node.replaceWith(node) : this.host.append(node);
  }
  titled(id, title, ...children) { return el('section.block', { id, tabindex: '-1' }, el('h3', {}, title), ...children); }
  links() {
    const nav = this.host.querySelector('nav.contents'); if (!nav) return;
    const found = [...this.host.querySelectorAll('section.block')].map(s => el('a', { href: `#${s.id}` }, s.querySelector('h3').textContent)); if (nav.childElementCount !== found.length) nav.replaceChildren(...found);
  }

  // ---- the head ----
  head(c) {
    const i = c.record.interpretation, running = !c.ended, stopped = c.ended && c.status !== 'finished';
    return el('div.head', {}, el('h2', { id: 'result-title', tabindex: '-1' }, c.record.request?.title || c.title || 'Untitled problem'),
      i ? el('div.statement', {}, wide(...i.statement.map(x => formula(x, true))), el('p.where', {}, ...this.declared(i))) : null,
      el('p.meta', {}, el('span', {}, `Calculation ${c.number}`), c.record.digest ? el('span.digest', { title: c.record.digest }, c.record.digest.slice(7, 19)) : null, running ? el('span', {}, c.progress ? `calculating: ${c.progress}` : c.status === 'queued' ? 'waiting' : 'calculating') : el('span', {}, stopped ? '' : `${numberText(c.seconds, 3)} s`)),
      stopped ? el('p.notice.warn', { role: 'status' }, el('strong', {}, { cancelled: 'Cancelled.', time_limit: 'Stopped at the time limit.', memory_limit: 'Stopped at the memory limit.' }[c.status] ?? 'Not finished.'), ` ${c.message} ${c.record.results ? 'The results below were finished before.' : ''}`) : null,
      ...(c.record.problems ?? []).map(p => el('p.notice.warn', {}, el('strong', {}, `${p.part}: `), p.message)), this.revision(c), el('nav.contents', { 'aria-label': 'Parts of the result' }));
  }
  declared(i) {
    const items = [...i.domain, ...i.hypotheses]; return items.flatMap((x, k) => [k ? ', ' : 'for ', formula(x)]);
  }
  revision(c) {
    const v = c.record.revision; if (!v) return null;
    return el('p.notice', {}, 'This request was derived from ', el('span.digest', { title: v.digest }, v.digest.slice(7, 19)), v.changes.length ? ` with ${count(v.changes.length, 'change')}: ` : ' without a change.', ...v.changes.map((x, k) => [k ? '; ' : '', el('code', {}, x.field), ' ', x.from ? [el('code', {}, x.from), ' → '] : '', el('code', {}, x.to || '(none)')]));
  }

  // ---- conditions ----
  /** The conditions that a reader should know about. Statements about numbers that are proved say nothing about the problem. */
  conditions(list, name = 'Needs') {
    const seen = new Set(), shown = list.filter(k => !(k.constant && k.status === 'proved') && !seen.has(k.text) && seen.add(k.text)); if (!shown.length) return null;
    const open = shown.filter(k => !['proved', 'assumed'].includes(k.status)), rest = shown.filter(k => !open.includes(k));
    return el('div.conditions', {}, open.length ? el('ul', {}, open.map(k => this.condition(k))) : null,
      rest.length ? el('p', {}, `${name} `, ...rest.flatMap((k, j) => [j ? ', ' : '', inline(k), el('span.why', {}, k.status === 'assumed' ? ' (assumed)' : ' (proved)')])) : null);
  }
  condition(k) {
    const at = k.witness.length ? [' at ', k.witness.join(', ')] : [];
    return el('li', {}, el('span.needs', {}, 'Needs ', inline(k)), status(k.status, [k.status === 'contradicted' ? 'fails' : words(k.status)[1], ...at].join('')), k.assume ? el('button.assume', { type: 'button', title: 'Make a new request with this assumption', onclick: () => this.actions.assume(k.assume) }, 'Assume it') : null);
  }
  details(q, more = []) {
    const rows = [q.convention ? ['Convention', q.convention] : null, q.reason ? ['Reason', sentence(q.reason)] : null, q.rules?.length ? ['Rules', q.rules.join(', ')] : null, ...more].filter(Boolean); const text = q.lines.filter(l => !l.status).map(l => l.text).join('\n'), tex = q.lines.filter(l => l.latex).map(l => l.latex).join('\n');
    if (!rows.length && !text) return null;
    return el('details.fine', {}, el('summary', {}, 'Details'), rows.length ? el('dl', {}, rows.map(([a, b]) => [el('dt', {}, a), el('dd', {}, b)])) : null, text ? el('pre', { tabindex: '0' }, text) : null, text ? el('div.copies', {}, this.copy('Copy text', text), tex ? this.copy('Copy LaTeX', tex) : null) : null);
  }
  copy(name, text) {
    const b = el('button.small', { type: 'button', onclick: async () => { try { await navigator.clipboard.writeText(text); b.textContent = 'Copied'; } catch { b.textContent = 'Not possible here'; } setTimeout(() => { b.textContent = name; }, 1600); } }, name); return b;
  }

  // ---- exact results ----
  quantities(list) {
    return el('div.quantities', {}, list.map(q => el('article.quantity', { dataset: { quantity: q.id } }, el('header', {}, el('h4', {}, ...(q.parts ? label(q.parts) : [q.title])), status(q.status)),
      el('div.value', {}, q.lines.length ? wide(...q.lines.map(l => l.status ? el('p.identity', {}, el('span', {}, ...label(l.parts)), status(l.status)) : l.role === 'interval' ? el('p.for', {}, 'for ', formula(l)) : l.math ? formula(l, true) : el(l.latex || /=/.test(l.text) ? 'code.plain-formula' : 'p', {}, l.text))) : el('p', {}, sentence(q.reason || 'No value')),
        this.conditions(q.conditions), q.direction_conditions?.length ? this.conditions(q.direction_conditions, 'The directions need') : null, this.details(q)))));
  }
  geodesic(x) {
    const g = x.geodesic, d = x.development;
    return el('div.quantities', {}, g ? el('article.quantity', {}, el('header', {}, el('h4', {}, 'Equations'), status(g.status)), el('div.value', {}, wide(...g.equations.map(l => formula(l, true))), this.conditions(g.conditions), g.note ? el('p', {}, g.note) : null, el('details.fine', {}, el('summary', {}, 'First-order system with the initial values'), wide(...g.system.map(l => formula(l, true)))))) : null,
      g ? el('article.quantity', {}, el('header', {}, el('h4', {}, 'Squared speed'), status(g.squared_speed.conserved, g.squared_speed.conserved === 'proved' ? 'conserved, proved' : 'conservation not decided')), el('div.value', {}, wide(formula(g.squared_speed.line, true)), el('p', {}, 'At the start it is ', formula(g.squared_speed.initial), '.'))) : null,
      d ? el('article.quantity', {}, el('header', {}, el('h4', {}, 'Second patch'), status(d.status, d.status === 'proved' ? 'same metric, proved' : 'not proved')), el('div.value', {}, wide(formula(d.line, true)), el('p', {}, d.reason))) : null, (x.checks ?? []).map(k => this.check(k)));
  }
  check(k) {
    const residuals = [...k.equations, ...k.initial].filter(e => e.status !== 'zero');
    return el('article.quantity', { dataset: { check: k.status } }, el('header', {}, el('h4', {}, k.title), status(k.status)), el('div.value', {}, wide(...k.functions.map(f => formula(f, true))), el('p', {}, 'Checked for ', formula(k.interval), k.status === 'verified' || k.status === 'conditional' ? '. All residuals are exactly zero.' : '.'),
      residuals.length ? el('ul.residuals', {}, residuals.map(e => el('li', {}, 'Residual of ', el('code', {}, e.equation), ': ', inline(e), ' ', status(e.status), e.witness.length ? ` at ${e.witness.join(', ')}` : ''))) : null, k.reason ? el('p', {}, sentence(k.reason)) : null, this.conditions(k.conditions)));
  }
  solution(s) {
    return el('div.quantities', {}, s.branches.length ? s.branches.map(b => el('article.quantity', {}, el('header', {}, el('h4', {}, ...(b.case ? ['Case ', ...label(b.parts ?? [[b.case, 'text']])] : ['Solution'])), status(b.check.status)), el('div.value', {}, wide(formula(b.line, true)), el('p', {}, 'Substituted into the equation and the initial value, for ', formula(b.check.interval), '.'), this.conditions(b.check.conditions)))) :
      el('article.quantity', {}, el('header', {}, el('h4', {}, 'Solution'), status(s.status)), el('div.value', {}, el('p', {}, sentence(s.reason)))));
  }
  run(u, comparisons) {
    const d = u.diagnostics, one = k => `${count(u.counts[k], 'requested value')} ${words(k)[1]}`;
    return el('div.quantities', {}, el('article.quantity', { dataset: { run: u.status } }, el('header', {}, el('h4', {}, 'Course'), status(u.status)), el('div.value', {}, el('p.lead', {}, u.reason ? sentence(u.reason) : `The solver reached ${u.target}. This does not prove that a solution exists.`),
        u.event ? el('p', {}, `The last computed place inside is at ${numberText(u.event.inside.t, 14)}, the first one outside at ${numberText(u.event.outside.t, 14)}. Later values are not reported.`) : null, el('p', {}, Object.keys(u.counts).map(one).join(', '), '.'))),
      comparisons.map(c => el('article.quantity', {}, el('header', {}, el('h4', {}, c.kind === 'change' ? 'Change since the start' : 'Difference')), el('div.value', {}, el('table.compact', {}, el('thead', {}, el('tr', {}, ['Compared', 'Largest', 'At the last value'].map(t => el('th', { scope: 'col' }, t)))), el('tbody', {}, c.names.map((n, k) => el('tr', {}, el('th', { scope: 'row' }, n), el('td', {}, numberText(c.largest[k], 3)), el('td', {}, numberText(c.last[k], 3)))))), el('p.why', {}, `At ${count(c.times, 'value')} of the parameter. The largest entries count by size.`)))),
      el('article.quantity', {}, el('header', {}, el('h4', {}, 'Solver')), el('div.value', {}, el('p', {}, `${d.solver}, ${d.type}, tolerances ${numberText(d.abstol, 3)} (absolute) and ${numberText(d.reltol, 3)} (relative). ${count(d.accepted, 'accepted step')}, ${d.rejected} rejected, ${count(d.evaluations, 'evaluation')}. The tolerances control single steps. They are no bound for the error.`))));
  }

  // ---- points ----
  point(p, r) {
    const values = p.values.filter(v => v.text !== undefined), given = Object.entries(r.request.values ?? {}).map(([k, v]) => `${k} = ${v}`).join(', '), special = values.some(v => v.special), rank = p.rank;
    const head = el('header', {}, el('h4', {}, `${p.label}: `, ...p.at.flatMap((x, k) => [k ? ', ' : '', el('i.symbol', {}, x.name), ' = ', formula(x)])), status(p.status));
    const ranks = { rank_two: 'The rank of the chart is two', rank_deficient: 'The rank of the chart is less than two at these values' };
    return el('article.point', { dataset: { point: p.label } }, head, rank ? el('p', {}, ranks[rank.exact] ?? `The rank of the chart is ${words(rank.exact)[1]} there`, ...(rank.line ? [', ', formula(rank.line)] : []), '.') : null, rank?.warning ? el('p.notice.warn', {}, rank.warning) : null,
      values.length ? el('div.scroll', { tabindex: '0', role: 'group', 'aria-label': `Values at ${p.label}` }, el('table', {}, el('thead', {}, el('tr', {}, ['Quantity', 'Exact', special ? `With ${given}` : null, 'Float64', 'Status'].filter(Boolean).map(t => el('th', { scope: 'col' }, t)))),
        el('tbody', {}, p.values.map(v => el('tr', {}, el('th', { scope: 'row' }, ...label(v.parts ?? [[v.title, 'text']])), el('td', {}, v.text === undefined ? el('span.why', {}, v.reason || '—') : formula(v)), special ? el('td', {}, v.special ? el('code', {}, v.special) : '') : null, el('td.numbers', {}, (v.numbers ?? []).map(number).join(', ')), el('td', {}, status(v.status))))))) :
        el('p', {}, p.status === 'outside_domain' ? 'The point lies outside the declared domain. No quantity is evaluated there.' : sentence(p.values[0]?.reason || 'No quantity has a value here')));
  }

  // ---- tables ----
  tables(c) {
    const host = el('div', {}), state = c.table ??= { table: 0, page: 0, only: 'all' }, SIZE = 25;
    const draw = focus => {
      const list = c.record.tables, t = list[state.table], kinds = t.columns.map(x => x.kind), first = kinds.indexOf('status'), rows = t.rows.map((r, k) => [k, r]).filter(([, r]) => state.only === 'all' || first < 0 || r.some((x, j) => kinds[j] === 'status' && x !== 'valid')), pages = Math.max(1, Math.ceil(rows.length / SIZE)); state.page = Math.min(state.page, pages - 1);
      const turn = (step, name, words) => el('button.small', { type: 'button', 'aria-label': words, disabled: state.page + step < 0 || state.page + step >= pages, onclick: () => { state.page += step; draw(name); }, dataset: { focus: name } }, step < 0 ? '←' : '→');
      host.replaceChildren(el('div.bar', {}, list.length > 1 ? el('div.tabs', { role: 'group', 'aria-label': 'Table' }, list.map((x, k) => el('button', { type: 'button', 'aria-pressed': String(k === state.table), dataset: { focus: `t${k}` }, onclick: () => { Object.assign(state, { table: k, page: 0, only: 'all' }); draw(`t${k}`); } }, x.title))) : el('p', {}, t.title),
          el('button.small', { type: 'button', onclick: () => this.actions.download(`tables/${t.id}.csv`), disabled: !c.ended }, icon('down'), 'CSV')),
        el('div.scroll.values', { tabindex: '0', role: 'group', 'aria-label': t.title }, el('table', {}, el('thead', {}, el('tr', {}, el('th', { scope: 'col' }, '#'), t.columns.map(x => el('th', { scope: 'col' }, x.kind === 'status' ? x.title === 'status' ? 'status' : `status ${x.title.replace(/_status$/, '')}` : x.kind === 'exact' ? `${x.title} exact` : x.title)))),
          el('tbody', {}, rows.slice(SIZE * state.page, SIZE * (state.page + 1)).map(([k, r]) => el('tr', {}, el('th', { scope: 'row' }, String(k + 1)), r.map((x, j) => el('td', { title: kinds[j] === 'number' && typeof x === 'number' ? String(x) : null }, kinds[j] === 'status' ? status(x) : kinds[j] === 'exact' ? el('code', {}, x) : x === null ? '—' : kinds[j] === 'difference' ? numberText(x, 3) : number(x)))))))),
        el('div.bar', {}, el('span', { 'aria-live': 'polite' }, rows.length ? `Rows ${SIZE * state.page + 1} to ${Math.min(rows.length, SIZE * (state.page + 1))} of ${rows.length}` : 'No row'), turn(-1, 'back', 'Previous rows'), turn(1, 'on', 'Next rows'),
          first < 0 ? null : el('label.switch', {}, el('input', { type: 'checkbox', checked: state.only !== 'all', dataset: { focus: 'only' }, onchange: e => { state.only = e.target.checked ? 'open' : 'all'; state.page = 0; draw('only'); } }), 'Only rows without a full set of values')));
      if (focus) host.querySelector(`[data-focus="${focus}"]:not(:disabled)`)?.focus();
    };
    draw(); return host;
  }

  // ---- files ----
  files(c) {
    const r = c.record, e = r.environment, file = (name, words, kind) => el('button', { type: 'button', onclick: () => this.actions.download(name) }, el('span', {}, words), el('small', {}, kind)), replay = 'julia --startup-file=no --project=web web/replay.jl FILE.zip';
    return el('div', {}, el('div.files', {}, el('button.primary', { type: 'button', onclick: () => this.actions.download('archive', this.viewer ? { view: this.viewer.view(), image: this.picture().toDataURL('image/png') } : null) }, el('span', {}, 'Archive with everything'), el('small', {}, 'ZIP')), file('record.json', 'Record', 'JSON'), file('request.json', 'Request', 'JSON'), r.previous_request ? file('previous-request.json', 'Previous request', 'JSON') : null, file('results.tex', 'Results with restrictions', 'LaTeX'),
        (r.tables ?? []).map(t => file(`tables/${t.id}.csv`, t.title, 'CSV')), (r.figures ?? []).filter(f => f.svg).map(f => file(`figures/${f.id}.svg`, f.title, 'SVG'))),
      el('p', {}, 'The archive can be calculated again without this page. The command compares every result and reports what differs.'), el('div.command', {}, el('pre', { tabindex: '0' }, replay), this.copy('Copy', replay)),
      el('details.fine', {}, el('summary', {}, 'Request and program'), el('dl', {}, [['Request', r.digest], ['Revision', e.revision || 'unknown'], ['Source files', e.source], ['Packages', Object.entries(e.versions).sort().map(([k, v]) => `${k} ${v}`).join(', ')], ['Rules', e.rules], ['Platform', e.platform], ['Precision', e.precision]].map(([a, b]) => [el('dt', {}, a), el('dd', {}, b)]))));
  }
  replay(x) {
    const kinds = { drift: 'differs', rewritten: 'written differently, proved equal', solver: 'detail of the solver' }, title = { reproduced: 'The saved results are reproduced', drift: 'The new results differ from the saved ones', recomputed: 'The file held a request without results' }[x.status];
    const FIRST = 10, line = more => d => el('tr', {}, el('th', { scope: 'row' }, el('code', {}, d.place.split(/(?<=\.)/).map(s => [s, el('wbr')]))), el('td', {}, el('code', {}, d.saved)), el('td', {}, el('code', {}, d.recomputed)), more ? el('td', {}, kinds[d.kind] ?? d.kind) : null);
    const rows = (list, more) => {
      const body = el('tbody', {}, list.slice(0, FIRST).map(line(more))), rest = list.length - FIRST;
      return [el('div.scroll', { tabindex: '0', role: 'group', 'aria-label': 'Differences' }, el('table', {}, el('thead', {}, el('tr', {}, ['Place', 'Saved', 'New', more ? 'Kind' : null].filter(Boolean).map(t => el('th', { scope: 'col' }, t)))), body)),
        rest > 0 ? el('button.small', { type: 'button', onclick: e => { body.append(...list.slice(FIRST).map(line(more))); e.target.remove(); } }, `Show ${rest} more`) : null];
    };
    return el('section.block.replay', { id: 'comparison', dataset: { replay: x.status }, tabindex: '-1' }, el('h3', {}, 'Comparison with the saved file'), el(`p.notice.${x.status === 'drift' ? 'warn' : 'fine-notice'}`, {}, el('strong', {}, `${title}.`), x.status === 'recomputed' ? ' It was calculated for the first time.' : ` ${count(x.numbers, 'number')} compared, ${x.identical} identical. ${x.environment === 'same' ? 'The program is the same.' : x.environment === 'different' ? 'The program is a different one.' : 'The file does not name its program.'}`),
      x.differences.length ? rows(x.differences, true) : null, x.total > x.differences.length ? el('p', {}, `and ${x.total - x.differences.length} more`) : null, x.environment_changes.length ? el('details.fine', {}, el('summary', {}, 'Differences of the program'), rows(x.environment_changes, false)) : null);
  }

  // ---- figures ----
  figures(c) {
    const list = c.record.figures ?? []; this.viewer?.close(); this.viewer = null; this.renewTabs = null;
    if (!list.length) return c.ended ? (c.record.results && c.record.request.kind !== 'equations' && !c.record.request.figure ? el('p.notice', {}, 'No figure was requested.') : null) : el('figure.plate.waiting', { 'aria-hidden': 'true' }, el('div.drawing', {}, el('span', {}, 'The figure appears here.')));
    const view = this.memory.get(c) ?? { figure: 0 }; this.memory.set(c, view); view.figure = Math.min(view.figure, list.length - 1);
    const tabs = el('div.tabs', { role: 'group', 'aria-label': 'Figures' }), plate = el('figure.plate', { id: 'plate' }, el('div'), el('div'), tabs), below = el('div.below', {}), node = el('div', {}, plate, below);
    // The other figures arrive after the first one. Only the tabs change then, and the figure on the screen stays.
    this.renewTabs = () => {
      tabs.hidden = list.length < 2; while (tabs.childElementCount < list.length) { const k = tabs.childElementCount; tabs.append(el('button', { type: 'button', onclick: () => { view.figure = k; draw(); } }, TABS[list[k].id] ?? list[k].title)); }
      [...tabs.children].forEach((x, k) => x.setAttribute('aria-pressed', String(k === view.figure)));
    };
    const draw = () => {
      this.viewer?.close(); this.viewer = null; const f = list[view.figure], drawing = el('div.drawing', f.kind === 'space' ? { tabindex: '0', role: 'application', 'aria-roledescription': 'rotatable figure', 'aria-label': `${f.title}. Use the arrow keys to turn the figure, plus and minus to zoom, Shift with the arrows to move it, and Home to reset it.` } : {});
      const tool = (name, words, action) => el('button.tool', { type: 'button', 'aria-label': words, title: words, onclick: action, dataset: { tool: name === 'collapse' ? 'expand' : name } }, icon(name)), space = f.kind === 'space', large = plate.classList.contains('expanded');
      plate.children[0].replaceWith(el('div.plate-head', {}, el('figcaption', {}, el('span.index', {}, `Fig. ${view.figure + 1}`), el('span', {}, f.title)), el('div.tools', {}, space ? [tool('plus', 'Zoom in', () => this.viewer.magnify(1.25)), tool('minus', 'Zoom out', () => this.viewer.magnify(0.8)), tool('reset', 'Reset the view', () => this.viewer.reset())] : null,
          tool('down', space ? 'Save the view as PNG' : 'Save the figure as SVG', () => space ? this.actions.picture(this.picture(), f.id) : this.actions.download(`figures/${f.id}.svg`)), tool(large ? 'collapse' : 'expand', large ? 'Close the large figure' : 'Expand the figure', () => this.expand(plate)))));
      plate.children[1].replaceWith(drawing); this.renewTabs();
      if (space) this.space(c, f, drawing, plate, below, view); else { drawing.classList.add('flat'); drawing.append(this.plane(f.svg)); below.replaceChildren(this.caption(f)); }
    };
    draw(); return node;
  }
  /** A plane figure without the title of its file, since the page shows one above the figure. */
  plane(text) {
    const svg = document.importNode(new DOMParser().parseFromString(text, 'image/svg+xml').documentElement, true), lines = svg.querySelectorAll('.title'), [w, h] = ['width', 'height'].map(k => Number(svg.getAttribute(k))), top = lines.length ? 10 + 20 * lines.length : 0;
    lines.forEach(x => x.remove()); svg.setAttribute('viewBox', `0 ${top} ${w} ${h - top}`); svg.style.setProperty('--wide', `${1.25 * w}px`); return svg;
  }
  caption(f) { return el('details.fine.caption', { open: false }, el('summary', {}, 'About this figure'), ...(f.scene?.caption?.map(x => el('p', {}, ...label(x))) ?? f.caption.map(x => el('p', {}, x)))); }
  expand(plate) {
    const on = plate.classList.toggle('expanded'), b = plate.querySelector('[data-tool=expand]'); b.replaceChildren(icon(on ? 'collapse' : 'expand')); b.setAttribute('aria-label', on ? 'Close the large figure' : 'Expand the figure'); b.title = b.getAttribute('aria-label');
    this.escape ??= e => { if (e.key === 'Escape') { const p = document.querySelector('.plate.expanded'); if (p) { this.expand(p); p.querySelector('[data-tool=expand]').focus(); } } }; removeEventListener('keydown', this.escape); if (on) addEventListener('keydown', this.escape);
  }
  legendOf(scene) {
    const frame = this.viewer.moving.length ? scene.layers.filter(l => ['T', 'N', 'B'].includes(l.id) && !this.viewer.shown.has(l.id)).flatMap(l => l.legend) : [];
    return [...scene.layers.filter(l => this.viewer.shown.has(l.id)).flatMap(l => { const c = (l.colorings ?? []).find(x => x.id === this.viewer.coloring); if (!c) return l.type === 'patch' && l.colorings?.length ? [{ kind: 'patch', color: l.color, text: [['surface patch', 'text']] }] : l.legend; return c.colors.length > 1 ? [...c.legend.filter(e => e.kind !== 'patch' && e.kind !== 'line'), { bar: c, text: c.label }, ...l.legend.filter(e => !['patch', 'line'].includes(e.kind))] : [...c.legend, ...l.legend.filter(e => !['patch', 'line'].includes(e.kind))]; }), ...frame];
  }
  picture() { const f = this.figure; return this.viewer.picture((f.record?.title || f.title).replaceAll('`', ''), this.legendOf(f.scene)); }

  /** A figure in space with its layers, colours and the inspection of one node. */
  space(c, f, drawing, plate, below, view) {
    const s = f.scene, table = c.record.tables.find(t => t.id === s.table), names = c.record.request.parameters, legend = el('ul.legend', { 'aria-label': 'Legend' }), readout = el('div.readout', { 'aria-live': 'polite', 'aria-atomic': 'true' }); this.figure = f;
    const showLegend = () => legend.replaceChildren(...this.legendOf(s).map(e => { const canvas = el('canvas', { 'aria-hidden': 'true' }), w = Math.ceil(keyWidth(e)) + 2, k = devicePixelRatio || 1; canvas.width = w * k; canvas.height = 16 * k; canvas.style.width = `${w}px`; canvas.style.height = '16px'; const x = canvas.getContext('2d'); x.scale(k, k); drawKey(x, e, 0, 8); return el('li', {}, canvas, el('span', {}, ...label(e.text), e.bar ? el('span.unseen', {}, ` from ${numberText(e.bar.range[0], 3)} to ${numberText(e.bar.range[1], 3)}`) : '')); }));
    const v = this.viewer = new Viewer(drawing, s, { changed: x => { view.camera = x; showLegend(); }, picked: (node, sure) => { if (sure) inspect(node); else if (node !== null) values(node, true); else values(v.node, false); } });
    if (view.camera) { const { layers, ...rest } = view.camera; Object.assign(v, structuredClone(rest)); v.shown = new Set(layers); }
    const patch = s.layers[0], many = table ? table.rows.length : 0, n = patch.type === 'patch' ? (k => k < 0 ? many : k)(table.rows.findIndex(r => r[1] !== table.rows[0][1])) : many;
    // The columns of a quantity stand behind two for each parameter. Their names have a number if a parameter has the same name.
    const at = name => table.columns.findIndex((x, k) => k >= 2 * names.length && x.id.replace(/_\d+$/, '') === name);
    const row = node => { const k = String(node).split(',').map(Number); return k.length === 2 ? k[0] + n * k[1] : k[0]; };
    const values = (node, passing) => {
      if (node === null || node === undefined || !table) { readout.replaceChildren(); return; }
      const r = table.rows[row(node)], cell = (title, id, statusId) => { const x = r[at(id)], st = statusId ? r[at(statusId)] : 'valid'; return el('div.metric', {}, el('span', {}, ...title), x === null || x === undefined ? el('strong.absent', {}, words(st)[1]) : el('strong', {}, number(typeof x === 'number' ? Number(x.toPrecision(5)) : x))); };
      const extras = patch.type === 'patch' ? [['K', 'K_status', 'Gaussian curvature '], ['H', 'H_status', 'Mean curvature ']] : [['curvature', 'curvature_status', 'Curvature '], ['torsion', 'torsion_status', 'Torsion ']], symbols = { curvature: 'κ', torsion: 'τ' };
      readout.classList.toggle('passing', passing);
      readout.replaceChildren(el('div.metric.parameters', {}, el('span', {}, 'Sample'), el('strong', {}, names.flatMap((p, k) => [k ? ', ' : '', el('i.symbol', {}, p), ` = ${exact(r[k])}`]))), el('div.metric', {}, el('span', {}, 'Position'), r[at('position_status')] === 'valid' ? el('strong', {}, `(${['x', 'y', 'z'].map(d => number(Number(r[at(`position_${d}`)].toPrecision(4)))).join(', ')})`) : el('strong.absent', {}, words(r[at('position_status')])[1])),
        ...extras.filter(([id]) => at(id) >= 0).map(([id, st, title]) => cell([title, el('i.symbol', {}, symbols[id] ?? id)], id, st)));
    };
    const sliders = [], frame = node => {
      v.moving = !frameOn || !table ? [] : s.moving.flatMap((name, k) => { const r = table.rows[row(node)], j = at(`${name}_x`); if (j < 0 || r[at('position_status')] !== 'valid' || r[at(`${name}_status`)] !== 'valid') return []; const p = s.axes.map((a, d) => (r[at(`position_${'xyz'[d]}`)] - a.origin) / a.unit), q = s.axes.map((a, d) => r[j + d] * s.arrow / a.unit); return [{ tail: p, vector: q, color: s.layers.find(l => l.id === name)?.color ?? '#191919' }]; });
    };
    const inspect = node => { v.choose(node); view.node = node; const k = String(node).split(',').map(Number); sliders.forEach((x, j) => { x.value = k[j]; progress(x); x.setAttribute('aria-valuetext', `${names[j]} = ${table.rows[row(node)][j]}`); }); values(node, false); if (s.moving) frame(node); };
    const progress = x => x.style.setProperty('--progress', `${100 * x.value / Math.max(1, x.max)}%`);
    let frameOn = !!s.moving && s.layers.some(l => ['T', 'N', 'B'].includes(l.id));
    if (table) names.forEach((name, j) => { const max = patch.type === 'patch' ? (j ? many / n : n) - 1 : many - 1; sliders.push(el('input', { type: 'range', min: '0', max: String(max), step: '1', 'aria-label': `Sample of ${name}`, oninput: () => inspect(sliders.map(x => x.value).join(',')) })); });
    // The arrows of single samples would hide a curve together with the moving ones.
    if (frameOn && !view.camera) for (const l of ['T', 'N', 'B']) v.shown.delete(l);
    const check = (words, on, change) => el('label.switch', {}, el('input', { type: 'checkbox', checked: on, onchange: e => { change(e.target.checked); showLegend(); } }), ...words), title = l => ({ patch: ['Surface'], curve: ['Curve'], normal: ['Normals'], geodesic: ['Geodesic'], start: ['Start'], velocity: ['Velocity'], evaluated: ['Points'], T: ['Tangents ', el('i.symbol', {}, 'T')], N: ['Normals ', el('i.symbol', {}, 'N')], B: ['Binormals ', el('i.symbol', {}, 'B')] }[l.id] ?? [l.id]);
    const colorings = s.layers.flatMap(l => l.colorings ?? []), colors = colorings.length ? el('label.color', {}, 'Colour ', (() => { const x = el('select', { onchange: () => { v.coloring = x.value || null; v.update(); } }, el('option', { value: '' }, 'Plain'), colorings.map(k => el('option', { value: k.id }, COLORS[k.id] ?? plain(k.label)))); x.value = v.coloring ?? ''; return x; })()) : null;
    below.replaceChildren(el('div.layers', { role: 'group', 'aria-label': 'Shown in the figure' }, s.layers.map(l => check(title(l), v.shown.has(l.id), on => v.toggle(l.id, on))), frameOn ? check(['Moving frame'], true, on => { frameOn = on; frame(v.node ?? '0'); v.redraw(); }) : null, patch.type === 'patch' ? check(['Parameter lines'], v.grid, on => { v.grid = on; v.update(); }) : null, colors), legend,
      sliders.length ? el('div.inspector', {}, el('div.sliders', {}, sliders.map((x, j) => el('label', {}, el('i.symbol', {}, names[j]), x))), readout) : null, this.caption(f));
    drawing.append(el('p.drag-hint', { 'aria-hidden': 'true' }, icon('drag'), 'Drag to turn'));
    if (sliders.length) { const middle = view.node ?? (patch.type === 'patch' ? `${Math.round((n - 1) / 3)},${Math.round((many / n - 1) / 3)}` : String(Math.round((many - 1) / 4))); inspect(middle); }
    showLegend(); v.redraw();
  }
}
