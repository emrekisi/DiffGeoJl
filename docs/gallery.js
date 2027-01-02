// GitHub Pages serves one saved calculation at a time. No API session is opened.
import { el } from './calculator/formula.js';
import { Results } from './calculator/results.js';

const $ = selector => document.querySelector(selector);
const local = () => $('#local').showModal();
$('#launch').onclick = $('#edit-local').onclick = local;

function save(blob, name) {
  const link = el('a', { href: URL.createObjectURL(blob), download: name });
  document.body.append(link);
  link.click();
  link.remove();
  setTimeout(() => URL.revokeObjectURL(link.href), 20000);
}

class WorkedExample extends Results {
  head(c) {
    const node = super.head(c);
    node.querySelector('.meta').replaceWith(el('p.observation', {}, c.note));
    return node;
  }

  condition(k) {
    // Changing a hypothesis requires a new Julia calculation.
    return super.condition({ ...k, assume: null });
  }

  files(c) {
    const r = c.record;
    const file = (path, label, kind) => el('button', {
      type: 'button', onclick: () => this.actions.download(path)
    }, el('span', {}, label), el('small', {}, kind));
    const replay = 'julia --startup-file=no --project=web web/replay.jl ' + c.name + '-record.json';
    return el('div', {},
      el('div.files', {},
        file('record.json', 'Record', 'JSON'), file('request.json', 'Request', 'JSON'),
        file('results.tex', 'Results with restrictions', 'LaTeX'),
        (r.tables ?? []).map(t => file('tables/' + t.id + '.csv', t.title, 'CSV')),
        (r.figures ?? []).filter(f => f.svg).map(f => file('figures/' + f.id + '.svg', f.title, 'SVG'))),
      el('p', {}, 'Download the record to the repository folder. With the ',
        el('button.replay-link', { type: 'button', onclick: local }, 'local environment'),
        ' installed, repeat the calculation and compare its results.'),
      el('div.command', {}, el('pre', { tabindex: '0' }, replay), this.copy('Copy', replay)),
      super.files(c).querySelector('details'));
  }
}

async function load(path) {
  const response = await fetch(path);
  if (!response.ok) throw new Error('Cannot load ' + path);
  // Some static hosts already decompress .gz files on delivery.
  const data = new Uint8Array(await response.arrayBuffer());
  if (data[0] !== 0x1f || data[1] !== 0x8b) return JSON.parse(new TextDecoder().decode(data));
  const stream = new Blob([data]).stream().pipeThrough(new DecompressionStream('gzip'));
  return new Response(stream).json();
}

async function start() {
  const list = await load('calculator/examples.json');
  const name = new URLSearchParams(location.search).get('example') || 'torus';
  const chosen = list.find(p => p.name === name);
  for (const group of new Set(list.map(p => p.group))) {
    const options = el('optgroup', { label: group });
    $('#topics').append(el('h2', {}, group));
    for (const p of list.filter(p => p.group === group)) {
      const href = '?example=' + encodeURIComponent(p.name);
      $('#topics').append(el('a', { href, 'aria-current': p === chosen ? 'page' : null }, p.title));
      options.append(el('option', { value: href }, p.title));
    }
    $('#example').append(options);
  }
  $('#example').onchange = e => location.assign(e.target.value);
  if (!chosen) {
    $('#example').selectedIndex = -1;
    $('#loading').textContent = 'Unknown example. Choose one from the list.';
    return;
  }
  $('#example').value = '?example=' + encodeURIComponent(name);
  $('#open-local').href += $('#example').value;
  document.title = chosen.title + ' · DiffGeoJl';
  const { record, files } = await load('calculator/' + name + '.json.gz');
  for (const f of record.figures ?? []) if (f.svg) files['figures/' + f.id + '.svg'] = f.svg;
  const view = new WorkedExample($('#results'), {
    download(path) {
      const types = { json: 'application/json', tex: 'application/x-tex', csv: 'text/csv', svg: 'image/svg+xml' };
      save(new Blob([files[path]], { type: types[path.split('.').pop()] }), name + '-' + path.split('/').pop());
    },
    picture(canvas, id) {
      canvas.toBlob(blob => save(blob, name + '-' + id + '.png'), 'image/png');
    }
  });
  $('#loading').hidden = true;
  view.show({ record, name, note: chosen.note, ended: true, status: 'finished', seconds: 0 });
  const selected = $('#topics a[aria-current]');
  if (selected.offsetTop) $('#problem').scrollTop = Math.max(0, selected.offsetTop - $('#problem').clientHeight + 80);
  if (location.hash) document.getElementById(location.hash.slice(1))?.scrollIntoView();
}

start().catch(error => {
  console.error(error);
  $('#results').replaceChildren();
  $('#loading').hidden = false;
  $('#loading').replaceChildren('Unable to display this example. Try refreshing in a recent browser or open the ',
    el('a', { href: 'explorer.html' }, 'original explorer'), '.');
});
