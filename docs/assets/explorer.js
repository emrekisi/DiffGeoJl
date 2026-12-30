'use strict';
const $ = id => document.getElementById(id);
const slider = $('position');
const examples = {
  sphere: {
    title:'Sphere', label:'Colatitude <i>u</i>', start:12, view:[2.22, .39],
    formula:'<i>X</i>(<i>u</i>, <i>v</i>) = (2 sin <i>u</i> cos <i>v</i>, 2 sin <i>u</i> sin <i>v</i>, 2 cos <i>u</i>)',
    domain:'Radius 2 &nbsp; · &nbsp; 0 ≤ <i>u</i> ≤ π &nbsp; · &nbsp; <i>v</i> = π',
    hint:'Move to either pole to test the polar coordinates.'
  },
  helix: {
    title:'Helix', label:'Parameter <i>t</i>', start:28, view:[2.32,.39],
    formula:'<i>γ</i>(<i>t</i>) = (2 cos <i>t</i>, 2 sin <i>t</i>, <i>t</i>)',
    domain:'<i>t</i> ∈ ℝ &nbsp; · &nbsp; Two turns shown &nbsp; · &nbsp; ',
    hint:'The torsion sign depends on the binormal convention.'
  },
  circle: {
    title:'Circle', label:'Parameter <i>u</i>', start:35, view:[2.3,.84],
    formula:'<i>γ</i>(<i>u</i>) = (2 cos <i>θ</i>, 2 sin <i>θ</i>, 0)',
    domain:'<i>θ</i> = <i>u</i> + <i>u</i>³ &nbsp; · &nbsp; <i>u</i> ∈ ℝ &nbsp; · &nbsp; Radius 2',
    hint:'Equal steps in u change the speed but preserve curvature.'
  },
  line: {
    title:'Punctured line', label:'Parameter <i>t</i>', start:19, view:[-.39,.66],
    formula:'<i>γ</i>(<i>t</i>) = (<i>t</i>, <i>t</i>/<i>t</i>, 0)',
    domain:'−1 < <i>t</i> < 1 &nbsp; · &nbsp; <i>t</i> ≠ 0',
    hint:'Curvature is zero here. Frenet torsion is undefined.'
  }
};
const surface = [['gaussian_curvature','Gaussian curvature <i>K</i>'],['area_density','Area density'],['metric.det','det <i>g</i>']];
const curve = [['curvature','Curvature <i>κ</i>'],['torsion','Torsion <i>τ</i>'],['speed','Speed']];
let active = 'sphere', graph = false, reverse = false, yaw, pitch, timer;
const current = () => graph ? (slider.valueAsNumber ? 'south' : 'north') :
    active === 'helix' && reverse ? 'helix_c3' : active;
const sampleIndex = () => graph ? 0 : slider.valueAsNumber;

// The only input to this conversion is an exact coordinate from a bundled request.
function coordinate(raw) {
  const parts = /^(-?)(?:(\d+)\*?)?(pi)?(?:\/(\d+))?$/.exec(raw);
  if (!parts || !(parts[2] || parts[3])) throw Error('Unexpected sample coordinate');
  return (parts[1] ? -1 : 1) * Number(parts[2] || 1) * (parts[3] ? Math.PI : 1) / Number(parts[4] || 1);
}
function pretty(raw) {
  return raw.replaceAll('*pi','π').replaceAll('pi','π').replaceAll('-','−').replace(/\*?sqrt\((\d+)\)/g,'√$1');
}
function formatNumber(row, i) {
  if (row.mask[i] !== 'valid') return 'Undefined';
  const value = row.exact[i];
  if (value.includes('sin')) return '≈ ' + Number(row.float64[i]).toFixed(3);
  return pretty(value);
}
function draw() {
  const raw = plates[active].problem.sampling.points[slider.valueAsNumber][0];
  const title = examples[active].title + ', ' + plates[active].problem.parameters[0] + ' = ' + pretty(raw);
  $('drawing').innerHTML = drawPlate(active, coordinate(raw), yaw, pitch, graph, title);
}
function render() {
  const info = examples[active], key = current(), i = sampleIndex(), data = plates[key];
  const polar = active === 'sphere';
  const raw = plates[active].problem.sampling.points[slider.valueAsNumber][0];
  const angle = pretty(raw) + (polar ? '  ·  ' + Math.round(180*coordinate(raw)/Math.PI) + '°' : '');
  $('angle').textContent = angle;
  slider.setAttribute('aria-valuetext', angle);
  slider.style.setProperty('--progress', (slider.valueAsNumber / Number(slider.max) * 100) + '%');
  $('equation').innerHTML = graph ? '<i>z</i> = ' + (key==='south'?'−':'') + '√(4 − <i>x</i>² − <i>y</i>²)' : info.formula;
  $('constants').innerHTML = graph ? '<i>x</i>² + <i>y</i>² < 4 &nbsp; · &nbsp; (<i>x</i>, <i>y</i>) = (0, 0)' :
    info.domain + (active === 'helix' ? '<i>dB/ds</i> = ' + (reverse?'−':'') + 'τ<i>N</i>' : '');
  const rows = polar ? surface : curve;
  $('metrics').innerHTML = rows.map(([name, label]) => {
    const row = data.samples[name];
    const absent = row.mask[i] !== 'valid';
    return `<div class="metric"><span>${label}</span><strong class="${absent?'absent':row.exact[i].includes('sin') || row.exact[i].length>6 ?'approx':''}"
      title="${row.exact[i] || row.mask[i]}">${formatNumber(row,i)}</strong></div>`;
  }).join('');
  const invalid = data.samples[rows[0][0]].mask[i] !== 'valid';
  const status = $('status');
  status.classList.toggle('warn',invalid);
  let hint = info.hint;
  if (polar && invalid) hint = 'Rank drops at the pole. <button>Switch to the graph chart</button>';
  if (graph) hint = 'Regular at the same pole. <button>Return to polar coordinates</button>';
  if (active==='line' && invalid) hint = 'The point is missing because t/t is undefined at zero.';
  if (active==='helix') hint = (reverse?'C3':'do Carmo') + ' convention. <button>Use ' + (reverse?'do Carmo':'C3') + ' instead</button>';
  if (status.innerHTML !== hint) status.innerHTML = hint;
  $('case-name').textContent = key+'.toml';
  $('commands').textContent = [
    'julia --startup-file=no --project=m0 -e "using Pkg; Pkg.instantiate()"',
    `julia --startup-file=no --project=m0 m0/scripts/archive.jl run docs/requests/${key}.toml ${key}.archive.toml`,
    `julia --startup-file=no --project=m0 m0/scripts/archive.jl replay ${key}.archive.toml`
  ].join('\n');
  $('request').href = 'requests/'+key+'.toml';
  draw();
}
function resetView() {
  [yaw,pitch] = examples[active].view;
  draw();
}
function choose(key) {
  play(false);
  active=key;
  graph=reverse=false;
  const info = examples[key];
  [yaw,pitch] = info.view;
  slider.max = plates[key].problem.sampling.points.length-1;
  slider.value = info.start;
  $('fig-index').textContent = 'Fig. 0'+(Object.keys(examples).indexOf(key)+1);
  $('fig-name').textContent = info.title;
  $('parameter').innerHTML = info.label;
  for (const button of document.querySelectorAll('[data-example]'))
    button.setAttribute('aria-pressed',button.dataset.example===active);
  render();
}
$('examples').addEventListener('click', event => {
  const target = event.target.closest('[data-example]');
  if (target) choose(target.dataset.example);
});
$('status').addEventListener('click', event => {
  if (!event.target.closest('button')) return;
  play(false);
  if (active==='sphere') graph = !graph;
  else if (active==='helix') reverse = !reverse;
  render();
  $('status').querySelector('button')?.focus({preventScroll:true});
});
function play(on) {
  clearInterval(timer);
  timer=null;
  const button = $('animate');
  button.title = on ? 'Pause samples' : 'Play samples';
  button.setAttribute('aria-label',button.title);
  button.querySelector('use').setAttribute('href',on?'#pause':'#play');
  if (on) {
    if (slider.value===slider.max) slider.value = 0;
    graph=false;
    render();
    timer=setInterval(()=>{
      slider.stepUp();
      render();
      if (slider.value===slider.max) play(false);
    },225);
  }
}
slider.addEventListener('input',()=>{ play(false); graph=false; render(); });
$('animate').onclick = ()=>play(!timer);
document.addEventListener('visibilitychange',()=>{ if (document.hidden) play(false); });
$('reset-view').onclick = resetView;

const drawing = $('drawing');
let start;
drawing.onpointerdown = event => {
  if (!event.isPrimary || event.button!==0) return;
  start = [event.clientX,event.clientY,yaw,pitch];
  drawing.setPointerCapture(event.pointerId);
};
function rotate(a,b) {
  yaw=a;
  pitch=Math.max(-1.46,Math.min(1.46,b));
  draw();
}
drawing.onpointermove = event => {
  if (!start || !drawing.hasPointerCapture(event.pointerId)) return;
  rotate(start[2]+(event.clientX-start[0])*.009, start[3]+(event.clientY-start[1])*.009);
};
drawing.onlostpointercapture = ()=>{start=null;};
drawing.onkeydown = event => {
  const delta = {ArrowLeft:[-.1,0],ArrowRight:[.1,0],ArrowUp:[0,.1],ArrowDown:[0,-.1]}[event.key];
  if (delta) rotate(yaw+delta[0], pitch+delta[1]);
  else if (event.key==='Home') resetView();
  else return;
  event.preventDefault();
};
function expand(on) {
  $('plate').classList.toggle('expanded',on);
  for (const el of document.querySelectorAll('header, .intro, #examples, .results, .section, footer, .skip')) el.inert=on;
  const button = $('expand-view');
  button.title = on ? 'Close expanded figure' : 'Expand figure';
  button.setAttribute('aria-label', button.title);
  button.querySelector('use').setAttribute('href',on?'#collapse':'#expand');
  button.focus({preventScroll:true});
}
$('expand-view').onclick = () => expand(!$('plate').classList.contains('expanded'));

function downloads(on) {
  $('formats').hidden=!on;
  $('download').setAttribute('aria-expanded',on);
}
$('download').onclick = ()=>{ play(false); downloads($('formats').hidden); };
document.addEventListener('click',event=>{
  if (!event.target.closest('#download')) downloads(false);
});
document.addEventListener('keydown', event=>{
  if (event.key!=='Escape') return;
  if (!$('formats').hidden) { downloads(false); $('download').focus(); }
  else if ($('plate').classList.contains('expanded')) expand(false);
});
function save(text,type,suffix) {
  const url=URL.createObjectURL(new Blob([text],{type}));
  const a=document.createElement('a');
  a.href=url;
  a.download='DiffGeoJl-'+current()+suffix;
  a.click();
  setTimeout(()=>URL.revokeObjectURL(url),10000);
}
$('save-svg').onclick = ()=>{
  const svg = drawing.querySelector('svg').cloneNode(true);
  const desc = document.createElementNS(svg.namespaceURI,'desc');
  desc.textContent = 'DiffGeoJl · M0Trial · '+current()+'.toml · '+$('equation').textContent+' · '+$('constants').textContent;
  svg.prepend(desc);
  save(new XMLSerializer().serializeToString(svg),'image/svg+xml','-'+sampleIndex()+'.svg');
};
$('save-csv').onclick = ()=>{
  const {samples,problem,environment,rules}=plates[current()];
  const rows=[['request','M0Trial','rules','convention',...problem.parameters,'quantity','exact','float64','status']];
  problem.sampling.points.forEach((point,i)=>{
    for (const row of Object.values(samples))
      rows.push([current(),environment.prototype,rules,active==='helix'?problem.torsion:'',...point,row.name,row.exact[i],row.float64[i],row.mask[i]]);
  });
  save(rows.map(row=>row.map(s=>'"'+s.replaceAll('"','""')+'"').join(',')).join('\r\n')+'\r\n','text/csv;charset=utf-8','.csv');
};
$('copy').onclick = async ()=>{
  play(false);
  const label=$('copy').querySelector('span');
  try {
    await navigator.clipboard.writeText($('commands').textContent);
    label.textContent='Copied';
  } catch {
    const range=document.createRange();
    range.selectNodeContents($('commands'));
    const selection=window.getSelection();
    selection.removeAllRanges();
    selection.addRange(range);
    label.textContent='Selected for copying';
  }
  setTimeout(()=>{label.textContent='Copy commands';},2300);
};
function locationMarker() {
  let section='explorer';
  for (const id of ['julia','references']) if ($(id).getBoundingClientRect().top < window.innerHeight*.42) section=id;
  if (innerHeight+scrollY>=document.documentElement.scrollHeight-2) section='references';
  for (const a of document.querySelectorAll('nav a')) {
    if (a.hash==='#'+section) a.setAttribute('aria-current','location');
    else a.removeAttribute('aria-current');
  }
}
choose('sphere');
locationMarker();
window.addEventListener('scroll',locationMarker,{passive:true});
