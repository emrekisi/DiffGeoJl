// The figure in space. A scene is data from the service: points in the numbers that the axes show, cells,
// lines, arrows, marks and colours. This file turns and draws it and computes nothing about the problem.
//
// Three canvases lie on top of each other: the axes, the objects and the names. The objects are drawn
// with WebGL. Without it, they are sorted by their distance and painted one after the other.
import { drawLabel, labelWidth } from './formula.js';

const INK = '#191919', TEXT = '#535e70', GRID = '#e2e6ed', FRAME = '#b4bcc8', NO_VALUE = '#a9a9a9';
const RAD = Math.PI / 180, FONT = '"Plex", "Segoe UI", Arial, sans-serif';
const add = (a, b, k = 1) => [a[0] + k * b[0], a[1] + k * b[1], a[2] + k * b[2]];
const dot = (a, b) => a[0] * b[0] + a[1] * b[1] + a[2] * b[2];
const clamp = (x, lo, hi) => Math.min(hi, Math.max(lo, x));
export const rgb = hex => [1, 3, 5].map(k => parseInt(hex.slice(k, k + 2), 16) / 255);

/** Round numbers between lo and hi, about n of them and at least two. */
export function ticks(lo, hi, n) {
  const raw = (hi - lo) / n, p = 10 ** Math.floor(Math.log10(raw)), m = raw / p;
  const step = (m <= 1.5 ? 1 : m <= 3.5 ? 2 : m <= 7.5 ? 5 : 10) * p, out = [];
  for (let k = Math.ceil(lo / step - 1e-9); k <= hi / step + 1e-9; k++) out.push(Number((k * step).toPrecision(12)));
  return out.length > 1 || n > 9 ? out : ticks(lo, hi, n + 1);
}
export const numberText = (x, digits = 9) => String(Number(x.toPrecision(digits))).replaceAll('-', '−');

const VERTEX = `
attribute vec3 position; attribute vec3 normal; attribute float value;
uniform vec3 right, up, eye, center; uniform vec4 place; uniform float depth, bias;
varying float shade, scalar;
void main() {
  vec3 p = position - center; float light = abs(dot(normal, normalize(eye + 0.45 * up - 0.4 * right)));
  shade = light; scalar = value;
  gl_Position = vec4(dot(right, p) * place.x + place.z, dot(up, p) * place.y + place.w, -dot(eye, p) / depth - bias, 1.0);
}`;
const FRAGMENT = `
precision mediump float; varying float shade, scalar;
uniform vec4 color; uniform float mapped, contrast; uniform sampler2D ramp;
void main() {
  vec4 c = mapped > 0.5 ? texture2D(ramp, vec2((scalar * 64.0 + 0.5) / 65.0, 0.5)) : color;
  gl_FragColor = vec4(c.rgb * (1.0 - contrast + contrast * shade) * c.a, c.a);
}`;
const FLAT_VERTEX = 'attribute vec3 position; attribute vec3 color; varying vec3 c; void main() { c = color; gl_Position = vec4(position, 1.0); }';
const FLAT_FRAGMENT = 'precision mediump float; varying vec3 c; uniform float alpha; void main() { gl_FragColor = vec4(c * alpha, alpha); }';

/** Everything about WebGL: the surface lies in fixed buffers, and lines, arrows and marks are rebuilt for every picture. */
class Painter3D {
  constructor(canvas) {
    const gl = this.gl = canvas.getContext('webgl', { antialias: true, alpha: true, premultipliedAlpha: true });
    if (!gl) throw new Error('no WebGL');
    this.mesh = this.program(VERTEX, FRAGMENT); this.flat = this.program(FLAT_VERTEX, FLAT_FRAGMENT);
    this.dynamic = gl.createBuffer(); this.textures = new Map(); this.surfaces = new Map();
  }
  program(vertex, fragment) {
    const gl = this.gl, p = gl.createProgram();
    for (const [type, source] of [[gl.VERTEX_SHADER, vertex], [gl.FRAGMENT_SHADER, fragment]]) {
      const s = gl.createShader(type); gl.shaderSource(s, source); gl.compileShader(s); gl.attachShader(p, s);
    }
    gl.linkProgram(p);
    if (!gl.getProgramParameter(p, gl.LINK_STATUS)) throw new Error('the shaders do not work');
    const places = {};
    for (let k = gl.getProgramParameter(p, gl.ACTIVE_UNIFORMS); k--;) { const { name } = gl.getActiveUniform(p, k); places[name] = gl.getUniformLocation(p, name); }
    for (let k = gl.getProgramParameter(p, gl.ACTIVE_ATTRIBUTES); k--;) { const { name } = gl.getActiveAttrib(p, k); places[name] = gl.getAttribLocation(p, name); }
    return { p, ...places };
  }
  buffer(kind, data) { const gl = this.gl, b = gl.createBuffer(); gl.bindBuffer(kind, b); gl.bufferData(kind, data, gl.STATIC_DRAW); return b; }
  surface(layer) {
    if (!this.surfaces.has(layer)) {
      const gl = this.gl, E = gl.ELEMENT_ARRAY_BUFFER, triangles = list => new Uint16Array(list.flatMap(c => { const [a, b, d, e] = layer.cells.slice(4 * c, 4 * c + 4); return [a, b, d, a, d, e]; }));
      const all = Array.from({ length: layer.cells.length / 4 }, (_, k) => k), edges = new Uint16Array(layer.lines.flatMap(r => r.slice(1).flatMap((b, k) => [r[k], b])));
      const s = { points: this.buffer(gl.ARRAY_BUFFER, new Float32Array(layer.points)), normals: this.buffer(gl.ARRAY_BUFFER, layer.normals), edges: this.buffer(E, edges), edgeCount: edges.length, colorings: new Map() };
      for (const c of [null, ...(layer.colorings ?? [])]) {
        const bare = new Set(c?.bare ?? []), full = triangles(all.filter(k => !bare.has(k))), empty = triangles([...bare]), [lo, hi] = c?.range ?? [0, 1];
        s.colorings.set(c?.id ?? null, { full: this.buffer(E, full), fullCount: full.length, empty: this.buffer(E, empty), emptyCount: empty.length, ramp: c && this.ramp(c.colors),
          values: c && this.buffer(gl.ARRAY_BUFFER, new Float32Array(c.values.map(v => v === null || hi === lo ? 0 : (v - lo) / (hi - lo)))) });
      }
      this.surfaces.set(layer, s);
    }
    return this.surfaces.get(layer);
  }
  ramp(colors) {
    const gl = this.gl, t = gl.createTexture(), at = k => colors.length === 1 ? colors[0] : colors[k];
    gl.bindTexture(gl.TEXTURE_2D, t);
    gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA, 65, 1, 0, gl.RGBA, gl.UNSIGNED_BYTE, new Uint8Array(Array.from({ length: 65 }, (_, k) => [...rgb(at(k)).map(x => 255 * x), 255]).flat()));
    for (const [k, v] of [[gl.TEXTURE_MIN_FILTER, gl.LINEAR], [gl.TEXTURE_MAG_FILTER, gl.LINEAR], [gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE], [gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE]]) gl.texParameteri(gl.TEXTURE_2D, k, v);
    return t;
  }
  attribute(place, buffer, size) {
    const gl = this.gl; if (place === undefined || place < 0) return;
    if (!buffer) { gl.disableVertexAttribArray(place); gl.vertexAttrib1f(place, 0); return; }
    gl.bindBuffer(gl.ARRAY_BUFFER, buffer); gl.enableVertexAttribArray(place); gl.vertexAttribPointer(place, size, gl.FLOAT, false, 0, 0);
  }
  draw(v, { solid, hidden }) {
    const gl = this.gl, { w, h, right, up, eye } = v.frame, k = v.pixels, m = this.mesh;
    gl.viewport(0, 0, gl.drawingBufferWidth, gl.drawingBufferHeight); gl.clearColor(0, 0, 0, 0); gl.clear(gl.COLOR_BUFFER_BIT | gl.DEPTH_BUFFER_BIT);
    gl.enable(gl.DEPTH_TEST); gl.depthFunc(gl.LEQUAL); gl.enable(gl.BLEND); gl.blendFunc(gl.ONE, gl.ONE_MINUS_SRC_ALPHA);
    for (const l of v.visible('patch')) {
      const s = this.surface(l), id = (l.colorings ?? []).some(c => c.id === v.coloring) ? v.coloring : null, c = s.colorings.get(id);
      gl.useProgram(m.p); gl.uniform3fv(m.right, right); gl.uniform3fv(m.up, up); gl.uniform3fv(m.eye, eye); gl.uniform3fv(m.center, v.center);
      gl.uniform4f(m.place, 2 * v.scale / w, 2 * v.scale / h, 2 * v.pan[0] / w, -2 * v.pan[1] / h); gl.uniform1f(m.depth, v.reach); gl.uniform1f(m.bias, 0);
      this.attribute(m.position, s.points, 3); this.attribute(m.normal, s.normals, 3); this.attribute(m.value, c.values, 1);
      gl.uniform1f(m.mapped, c.ramp ? 1 : 0); gl.uniform1f(m.contrast, c.ramp ? 0.2 : 0.34); gl.uniform4f(m.color, ...rgb(l.color), 1);
      if (c.ramp) { gl.activeTexture(gl.TEXTURE0); gl.bindTexture(gl.TEXTURE_2D, c.ramp); gl.uniform1i(m.ramp, 0); }
      gl.bindBuffer(gl.ELEMENT_ARRAY_BUFFER, c.full); gl.drawElements(gl.TRIANGLES, c.fullCount, gl.UNSIGNED_SHORT, 0);
      gl.uniform1f(m.mapped, 0); gl.uniform4f(m.color, ...rgb(NO_VALUE), 1); gl.bindBuffer(gl.ELEMENT_ARRAY_BUFFER, c.empty); gl.drawElements(gl.TRIANGLES, c.emptyCount, gl.UNSIGNED_SHORT, 0);
      gl.uniform1f(m.contrast, 0); gl.uniform1f(m.bias, 0.0015); gl.uniform4f(m.color, 0.1, 0.13, 0.2, v.grid ? 0.2 : 0);
      if (v.grid) { gl.bindBuffer(gl.ELEMENT_ARRAY_BUFFER, s.edges); gl.lineWidth(k); gl.drawElements(gl.LINES, s.edgeCount, gl.UNSIGNED_SHORT, 0); }
    }
    // What lies behind a surface shows through it faintly.
    const f = this.flat, data = new Float32Array([...hidden, ...solid]); if (!data.length) return;
    gl.useProgram(f.p); gl.bindBuffer(gl.ARRAY_BUFFER, this.dynamic); gl.bufferData(gl.ARRAY_BUFFER, data, gl.DYNAMIC_DRAW);
    for (const [place, at] of [[f.position, 0], [f.color, 12]]) { gl.enableVertexAttribArray(place); gl.vertexAttribPointer(place, 3, gl.FLOAT, false, 24, at); }
    if (m.value >= 0 && m.value !== f.position && m.value !== f.color) gl.disableVertexAttribArray(m.value);
    if (m.normal >= 0 && m.normal !== f.position && m.normal !== f.color) gl.disableVertexAttribArray(m.normal);
    if (v.visible('patch').length) { gl.uniform1f(f.alpha, 0.3); gl.depthFunc(gl.GREATER); gl.depthMask(false); gl.drawArrays(gl.TRIANGLES, 0, hidden.length / 6); gl.depthMask(true); gl.depthFunc(gl.LEQUAL); }
    gl.uniform1f(f.alpha, 1); gl.drawArrays(gl.TRIANGLES, hidden.length / 6, solid.length / 6);
  }
}

/** The same picture without WebGL: every piece is painted over those behind it. */
class Painter2D {
  constructor(canvas) { this.context = canvas.getContext('2d'); }
  draw(v, { solid: flat, hidden }) {
    const c = this.context, { w, h, eye } = v.frame, items = [];
    c.setTransform(v.pixels, 0, 0, v.pixels, 0, 0); c.clearRect(0, 0, w, h);
    for (const l of v.visible('patch')) {
      const coloring = (l.colorings ?? []).find(x => x.id === v.coloring), bare = new Set(coloring?.bare ?? []), at = v.projected(l), edge = new Set();
      const steepest = add(add(eye, v.frame.up, 0.45), v.frame.right, -0.4), length = Math.hypot(...steepest);
      for (let k = 0; k < l.cells.length / 4; k++) {
        const ids = l.cells.slice(4 * k, 4 * k + 4), depth = ids.reduce((s, i) => s + at[3 * i + 2], 0) / 4, [lo, hi] = coloring?.range ?? [0, 1];
        const t = coloring && !bare.has(k) ? clamp((ids.reduce((s, i) => s + coloring.values[i], 0) / 4 - lo) / (hi - lo || 1), 0, 1) : 0;
        const color = rgb(bare.has(k) ? NO_VALUE : coloring ? coloring.colors[Math.round(t * (coloring.colors.length - 1))] : l.color), n = ids.reduce((s, i) => add(s, l.normals.subarray(3 * i, 3 * i + 3)), [0, 0, 0]);
        const contrast = coloring ? 0.2 : 0.34, light = 1 - contrast + contrast * Math.abs(dot(n, steepest)) / (length * Math.hypot(...n) || 1);
        items.push({ depth, points: ids.map(i => [at[3 * i], at[3 * i + 1]]), color: `rgb(${color.map(x => Math.round(255 * x * light))})` });
      }
      if (v.grid) for (const r of l.lines) for (let k = 1; k < r.length; k++) { const [a, b] = [r[k - 1], r[k]]; items.push({ depth: (at[3 * a + 2] + at[3 * b + 2]) / 2 + 0.004 * v.reach, line: [[at[3 * a], at[3 * a + 1]], [at[3 * b], at[3 * b + 1]]] }); }
    }
    for (let k = 0; k < flat.length; k += 18) {
      const p = [0, 6, 12].map(j => [(flat[k + j] + 1) * w / 2, (1 - flat[k + j + 1]) * h / 2]);
      items.push({ depth: -(flat[k + 2] + flat[k + 8] + flat[k + 14]) / 3 * v.reach + 0.03 * v.reach, points: p, color: `rgb(${[3, 4, 5].map(j => Math.round(255 * flat[k + j]))})`, order: k });
    }
    items.sort((a, b) => a.depth - b.depth || (a.order ?? 0) - (b.order ?? 0)); c.lineWidth = 0.8;
    for (const x of items) {
      c.beginPath(); (x.points ?? x.line).forEach(([a, b], k) => k ? c.lineTo(a, b) : c.moveTo(a, b));
      if (x.line) { c.strokeStyle = 'rgba(25,33,51,.2)'; c.stroke(); } else { c.closePath(); c.fillStyle = c.strokeStyle = x.color; c.fill(); c.stroke(); }
    }
    if (!v.visible('patch').length) return; c.globalAlpha = 0.3;
    for (let k = 0; k < hidden.length; k += 18) { c.beginPath(); for (const j of [0, 6, 12]) c.lineTo((hidden[k + j] + 1) * w / 2, (1 - hidden[k + j + 1]) * h / 2); c.fillStyle = `rgb(${[3, 4, 5].map(j => Math.round(255 * hidden[k + j]))})`; c.fill(); }
    c.globalAlpha = 1;
  }
}

/** Unit normals of the drawn mesh, for its shading only. */
function meshNormals(layer) {
  const p = layer.points, out = new Float32Array(p.length), at = i => [p[3 * i], p[3 * i + 1], p[3 * i + 2]];
  for (let k = 0; k < layer.cells.length; k += 4) {
    const ids = layer.cells.slice(k, k + 4), [a, b, c, d] = ids.map(at), u = add(c, a, -1), w = add(d, b, -1);
    const n = [u[1] * w[2] - u[2] * w[1], u[2] * w[0] - u[0] * w[2], u[0] * w[1] - u[1] * w[0]];
    for (const i of ids) for (let j = 0; j < 3; j++) out[3 * i + j] += n[j];
  }
  for (let i = 0; i < out.length; i += 3) { const s = Math.hypot(out[i], out[i + 1], out[i + 2]) || 1; for (let j = 0; j < 3; j++) out[i + j] /= s; }
  return out;
}

export class Viewer {
  /** `changed(view)` hears about every new view, `picked(node, sure)` about a node under the pointer or a chosen one. */
  constructor(host, scene, { changed = () => {}, picked = () => {} } = {}) {
    this.host = host; this.scene = scene; this.changed = changed; this.picked = picked; this.moving = []; this.node = null; this.hover = null; this.grid = true; this.pixels = 1; this.cache = new Map();
    this.layers = scene.layers.map(l => l.type === 'patch' ? { ...l, normals: meshNormals(l) } : l); this.shown = new Set(scene.layers.filter(l => l.visible).map(l => l.id));
    this.coloring = this.layers[0].type === 'patch' ? this.layers.flatMap(l => l.colorings ?? []).find(c => !c.constant)?.id ?? null : null;
    this.box = scene.axes.map(a => a.limits); this.center = this.box.map(([a, b]) => (a + b) / 2); this.reach = 0.55 * Math.hypot(...this.box.map(([a, b]) => b - a));
    this.home = { azimuth: scene.camera.azimuth, elevation: scene.camera.elevation, zoom: 1, pan: [0, 0] }; Object.assign(this, structuredClone(this.home));
    this.canvases = ['axes', 'objects', 'names'].map(name => { const c = document.createElement('canvas'); c.className = `layer-${name}`; c.setAttribute('aria-hidden', 'true'); host.append(c); return c; });
    this.prepare(); this.listen(); this.observer = new ResizeObserver(() => this.redraw()); this.observer.observe(host); document.fonts?.ready.then(() => this.redraw());
  }
  prepare() {
    try { this.painter = new Painter3D(this.canvases[1]); this.renderer = 'webgl'; } catch {
      const c = document.createElement('canvas'); c.className = 'layer-objects'; c.setAttribute('aria-hidden', 'true'); this.canvases[1].replaceWith(c); this.canvases[1] = c; this.painter = new Painter2D(c); this.renderer = 'canvas';
    }
    this.canvases[1].addEventListener('webglcontextlost', e => { e.preventDefault(); this.lost = true; });
    this.canvases[1].addEventListener('webglcontextrestored', () => { this.lost = false; this.painter = new Painter3D(this.canvases[1]); this.redraw(); });
  }
  close() { this.observer.disconnect(); cancelAnimationFrame(this.request); this.painter.gl?.getExtension('WEBGL_lose_context')?.loseContext(); this.canvases.forEach(c => c.remove()); }
  visible(type) { return this.layers.filter(l => l.type === type && this.shown.has(l.id)); }
  view() { const { azimuth, elevation, zoom, pan } = this; return { azimuth, elevation, zoom, pan: [...pan], layers: [...this.shown], coloring: this.coloring, grid: this.grid, node: this.node }; }

  // ---- the view ----
  axesOf(azimuth, elevation) {
    const [ca, sa, ce, se] = [Math.cos(azimuth * RAD), Math.sin(azimuth * RAD), Math.cos(elevation * RAD), Math.sin(elevation * RAD)];
    return { right: [-sa, ca, 0], up: [-se * ca, -se * sa, ce], eye: [ce * ca, ce * sa, se] };
  }
  /** The scale at which the box of the axes fits into the figure as it is seen at first. */
  fit(w, h) {
    const { right, up } = this.axesOf(this.home.azimuth, this.home.elevation), extent = d => this.box.reduce((s, [a, b], k) => s + Math.abs(d[k]) * (b - a), 0);
    return Math.min((w - 116) / extent(right), (h - 84) / extent(up), 1.2 * Math.min(w, h) / (this.reach / 0.55));
  }
  place(p) { const q = add(p, this.center, -1), { w, h, right, up, eye } = this.frame; return [w / 2 + this.pan[0] + this.scale * dot(right, q), h / 2 + this.pan[1] - this.scale * dot(up, q), dot(eye, q)]; }
  /** All points of a layer on the screen, calculated once for each picture. */
  projected(layer) {
    if (this.cache.has(layer)) return this.cache.get(layer); const p = layer.points, out = new Float64Array(p.length);
    for (let i = 0; i < p.length; i += 3) out.set(this.place([p[i], p[i + 1], p[i + 2]]), i);
    this.cache.set(layer, out); return out;
  }
  /** Whether a surface lies between the viewer and a place on the screen. */
  covered([x, y, z]) {
    const near = z + 0.02 * this.reach;
    return this.visible('patch').some(l => {
      const at = this.projected(l), c = l.cells;
      for (let k = 0; k < c.length; k += 4) for (let j = 1; j < 3; j++) {
        const a = 3 * c[k], b = 3 * c[k + j], d = 3 * c[k + j + 1], ux = at[b] - at[a], uy = at[b + 1] - at[a + 1], vx = at[d] - at[a], vy = at[d + 1] - at[a + 1], area = ux * vy - uy * vx; if (Math.abs(area) < 1e-9) continue;
        const px = x - at[a], py = y - at[a + 1], s = (px * vy - py * vx) / area, t = (ux * py - uy * px) / area;
        if (s >= 0 && t >= 0 && s + t <= 1 && at[a + 2] + s * (at[b + 2] - at[a + 2]) + t * (at[d + 2] - at[a + 2]) > near) return true;
      }
      return false;
    });
  }
  turn(azimuth, elevation) { this.azimuth = ((this.azimuth + azimuth + 180) % 360 + 360) % 360 - 180; this.elevation = clamp(this.elevation + elevation, -90, 90); this.update(); }
  /** Zoom by a factor and keep the point under `at` in its place. */
  magnify(factor, at) {
    const next = clamp(this.zoom * factor, 0.4, 12), k = next / this.zoom, { w, h } = this.frame, [x, y] = at ?? [w / 2, h / 2];
    this.pan = [(1 - k) * (x - w / 2) + k * this.pan[0], (1 - k) * (y - h / 2) + k * this.pan[1]]; this.zoom = next; this.update();
  }
  move(dx, dy) { this.pan = [this.pan[0] + dx, this.pan[1] + dy]; this.update(); }
  reset() { Object.assign(this, structuredClone(this.home)); this.update(); }
  update() { this.redraw(); this.changed(this.view()); }
  toggle(id, on) { on ? this.shown.add(id) : this.shown.delete(id); this.update(); }
  redraw() { cancelAnimationFrame(this.request); this.request = requestAnimationFrame(() => this.draw(devicePixelRatio || 1)); }

  // ---- drawing ----
  draw(pixels) {
    const w = this.host.clientWidth, h = this.host.clientHeight; if (!w || !h || this.lost) return;
    this.cache.clear(); this.pixels = pixels; this.frame = { w, h, ...this.axesOf(this.azimuth, this.elevation) }; this.scale = this.fit(w, h) * this.zoom;
    for (const c of this.canvases) if (c.width !== Math.round(w * pixels) || c.height !== Math.round(h * pixels)) { c.width = Math.round(w * pixels); c.height = Math.round(h * pixels); }
    this.drawAxes(this.start(0)); this.painter.draw(this, this.flatParts()); this.drawNames(this.start(2));
  }
  start(k) { const c = this.canvases[k].getContext('2d'); c.setTransform(this.pixels, 0, 0, this.pixels, 0, 0); c.clearRect(0, 0, this.frame.w, this.frame.h); c.lineJoin = 'round'; return c; }
  /** The faces of the box behind the objects with their lines, and the numbers and names at its edge. */
  drawAxes(c) {
    const { eye } = this.frame, back = this.box.map(([a, b], d) => eye[d] > 0 ? a : b), front = this.box.map(([a, b], d) => eye[d] > 0 ? b : a), line = (p, q) => { const a = this.place(p), b = this.place(q); c.moveTo(a[0], a[1]); c.lineTo(b[0], b[1]); };
    const at = (d, x, e, y, f, z) => { const p = []; p[d] = x; p[e] = y; p[f] = z; return p; }, middle = this.place(this.center);
    const marks = this.box.map(([lo, hi], d) => { const p = this.place(at(d, lo, (d + 1) % 3, 0, (d + 2) % 3, 0)), q = this.place(at(d, hi, (d + 1) % 3, 0, (d + 2) % 3, 0)); return ticks(lo, hi, clamp(Math.hypot(p[0] - q[0], p[1] - q[1]) / 52, 2, 7)); });
    c.lineWidth = 1; c.strokeStyle = GRID; c.beginPath();
    for (let d = 0; d < 3; d++) { const e = (d + 1) % 3, f = (d + 2) % 3; for (const x of marks[d]) { line(at(d, x, e, back[e], f, back[f]), at(d, x, e, front[e], f, back[f])); line(at(d, x, e, back[e], f, back[f]), at(d, x, e, back[e], f, front[f])); } }
    c.stroke(); c.strokeStyle = FRAME; c.beginPath();
    for (let d = 0; d < 3; d++) { const e = (d + 1) % 3, f = (d + 2) % 3, [lo, hi] = this.box[d]; for (const [y, z] of [[back[e], back[f]], [front[e], back[f]], [back[e], front[f]]]) line(at(d, lo, e, y, f, z), at(d, hi, e, y, f, z)); }
    c.stroke();
    for (let d = 0; d < 3; d++) {
      const [lo, hi] = this.box[d], places = d < 2 ? [[1 - d, front[1 - d], 2, back[2]]] : [[0, back[0], 1, front[1]], [0, front[0], 1, back[1]]];
      const edge = places.map(([e, y, f, z]) => [this.place(at(d, lo, e, y, f, z)), this.place(at(d, hi, e, y, f, z)), x => this.place(at(d, x, e, y, f, z))]).sort((p, q) => p[0][0] + p[1][0] - q[0][0] - q[1][0])[0];
      const [p, q, along] = edge, length = Math.hypot(q[0] - p[0], q[1] - p[1]); if (length < 34) continue;
      let n = [-(q[1] - p[1]) / length, (q[0] - p[0]) / length]; if (n[0] * ((p[0] + q[0]) / 2 - middle[0]) + n[1] * ((p[1] + q[1]) / 2 - middle[1]) < 0) n = [-n[0], -n[1]];
      const align = n[0] > 0.35 ? 'left' : n[0] < -0.35 ? 'right' : 'center'; c.strokeStyle = FRAME; c.fillStyle = TEXT; c.font = `12px ${FONT}`; c.textBaseline = 'middle'; c.textAlign = align; let widest = 0;
      for (const x of marks[d]) { const [a, b] = along(x), s = numberText(x); c.beginPath(); c.moveTo(a, b); c.lineTo(a + 5 * n[0], b + 5 * n[1]); c.stroke(); c.fillText(s, a + 10 * n[0], b + 12 * n[1]); widest = Math.max(widest, c.measureText(s).width); }
      const away = 24 + (align === 'center' ? 8 : widest * Math.abs(n[0])), name = this.scene.axes[d].name;
      drawLabel(c, name, (p[0] + q[0]) / 2 + away * n[0], (p[1] + q[1]) / 2 + (away + 4) * n[1], { size: 15, align, color: '#181f2b' });
    }
  }
  /** Lines, arrows and marks as triangles with a constant width on the screen: x, y, depth and colour of each corner. */
  flatParts() {
    const solid = [], hidden = []; let out = solid; const { w, h } = this.frame, corner = (x, y, z, bias, c) => out.push(2 * x / w - 1, 1 - 2 * y / h, -z / this.reach - bias, c[0], c[1], c[2]);
    const triangle = (a, b, c, z, bias, color) => { for (const p of [a, b, c]) corner(p[0], p[1], z, bias, color); }, white = [1, 1, 1];
    const strip = (p, width, bias, color) => {
      const n = p.length, side = p.map((_, k) => {
        const d = (i, j) => { const x = p[j][0] - p[i][0], y = p[j][1] - p[i][1], s = Math.hypot(x, y); return s < 1e-6 ? null : [-y / s, x / s]; };
        const a = k > 0 ? d(k - 1, k) : null, b = k < n - 1 ? d(k, k + 1) : null, u = a ?? b ?? [0, 0], v = b ?? a ?? [0, 0], s = [u[0] + v[0], u[1] + v[1]], m = Math.hypot(...s) || 1, stretch = 1 / Math.max(0.5, m / 2);
        return [s[0] / m * width / 2 * stretch, s[1] / m * width / 2 * stretch];
      });
      for (let k = 1; k < n; k++) {
        const [a, b, s, t] = [p[k - 1], p[k], side[k - 1], side[k]], A = [a[0] + s[0], a[1] + s[1], a[2]], B = [a[0] - s[0], a[1] - s[1], a[2]], C = [b[0] - t[0], b[1] - t[1], b[2]], D = [b[0] + t[0], b[1] + t[1], b[2]];
        for (const q of [A, B, C, A, C, D]) corner(q[0], q[1], q[2], bias, color);
      }
    };
    const disk = ([x, y, z], r, bias, color) => { for (let k = 0; k < 18; k++) { const [a, b] = [k, k + 1].map(j => [x + r * Math.cos(j * Math.PI / 9), y + r * Math.sin(j * Math.PI / 9)]); triangle([x, y], a, b, z, bias, color); } };
    const square = ([x, y, z], r, bias, color, turned = false) => { const q = (turned ? [[0, -1], [1, 0], [0, 1], [-1, 0]] : [[-1, -1], [1, -1], [1, 1], [-1, 1]]).map(([a, b]) => [x + r * a, y + r * b]); triangle(q[0], q[1], q[2], z, bias, color); triangle(q[0], q[2], q[3], z, bias, color); };
    const mark = (kind, p, color) => {
      const c = rgb(color), near = [0.03, 0.0305];
      if (kind === 'open_end') { disk(p, 6, near[0], c); disk(p, 3.8, near[1], white); } else if (kind === 'excluded') { square(p, 5.8, near[0], c); square(p, 3.6, near[1], white); }
      else if (kind === 'exit') { square(p, 9, near[0], white, true); square(p, 7.2, near[1], c, true); } else if (kind === 'unresolved') for (const s of [1, -1]) strip([[p[0] - 5, p[1] - 5 * s, p[2]], [p[0] + 5, p[1] + 5 * s, p[2]]], 2.8, near[1], c);
      else { const r = kind === 'isolated' ? 3.4 : 4.8; disk(p, r + 1.4, near[0], white); disk(p, r, near[1], c); }
    };
    // An arrow is drawn a little nearer than it is, so that the surface below does not cover it. A normal that points away lies behind its surface and shows through it faintly.
    const arrow = (tail, vector, color, normal = false) => {
      const a = this.place(tail), b = this.place(add(tail, vector)), x = b[0] - a[0], y = b[1] - a[1], s = Math.hypot(x, y), c = rgb(color), away = normal && b[2] < a[2], bias = away ? -0.004 : 0.016;
      const k = Math.min(1, s / 13), e = [x / s, y / s], neck = [b[0] - 12 * k * e[0], b[1] - 12 * k * e[1], b[2] + (a[2] - b[2]) * Math.min(1, 12 * k / s)], n = [-e[1], e[0]];
      const draw = s < 1 ? () => disk(b, 2.6, bias, c) : () => { strip([a, neck], 2.6 * k, bias, c); for (const q of [b, [neck[0] + 5 * k * n[0], neck[1] + 5 * k * n[1], neck[2]], [neck[0] - 5 * k * n[0], neck[1] - 5 * k * n[1], neck[2]]]) corner(q[0], q[1], q[2], bias, c); };
      draw(); if (away && !this.covered(a)) { out = hidden; draw(); out = solid; }
    };
    const triples = (list, k) => list.slice(3 * k, 3 * k + 3);
    for (const l of this.visible('path')) {
      const at = this.projected(l), coloring = (l.colorings ?? []).find(x => x.id === this.coloring), points = ([a, b]) => Array.from({ length: b - a + 1 }, (_, k) => Array.from(at.subarray(3 * (a + k), 3 * (a + k) + 3)));
      out = hidden; for (const r of [...l.runs, ...(coloring?.bare ?? [])]) if (r[1] > r[0]) strip(points(r), l.width, 0.011, rgb(l.color)); out = solid;
      const paint = (runs, color) => { for (const r of runs) if (r[1] > r[0]) { const p = points(r); strip(p, l.width + 3, 0.0095, white); if (typeof color === 'string') strip(p, l.width, 0.011, rgb(color)); else for (let k = 1; k < p.length; k++) strip([p[k - 1], p[k]], l.width, 0.011, color(r[0] + k)); } };
      if (!coloring) paint(l.runs, l.color); else {
        const [lo, hi] = coloring.range, n = coloring.colors.length, value = k => rgb(coloring.colors[Math.round(clamp(((coloring.values[k - 1] + coloring.values[k]) / 2 - lo) / (hi - lo || 1), 0, 1) * (n - 1))]);
        paint(coloring.bare ?? [], NO_VALUE); paint(coloring.runs, value);
      }
    }
    for (const l of this.visible('arrows')) for (let k = 0; k < l.tails.length / 3; k++) arrow(triples(l.tails, k), triples(l.vectors, k), l.color, l.id === 'normal');
    for (const m of this.moving) arrow(m.tail, m.vector, m.color);
    for (const type of ['patch', 'path']) for (const l of this.visible(type)) for (const m of l.marks) mark(m.kind, this.place(m.point), m.kind === 'isolated' ? l.color : INK);
    for (const l of this.visible('points')) for (let k = 0; k < l.points.length / 3; k++) mark('point', this.place(triples(l.points, k)), l.color);
    if (this.moving.length) mark('point', this.place(this.moving[0].tail), INK);
    return { solid, hidden };
  }
  drawNames(c) {
    // A name stands beside its point. If a point, another name or a curve is there already, it goes to the next free side. A point behind a surface is faint.
    const taken = this.visible('points').flatMap(l => l.names.map((_, k) => { const [x, y] = this.place(l.points.slice(3 * k, 3 * k + 3)); return [x - 5, y - 5, x + 5, y + 5]; })), free = b => taken.every(a => b[0] > a[2] || b[2] < a[0] || b[1] > a[3] || b[3] < a[1]);
    const curves = this.visible('path').flatMap(l => { const at = this.projected(l), out = []; for (let k = 0; k + 3 < at.length; k += 3) for (const s of [0, 0.25, 0.5, 0.75]) out.push([at[k] + s * (at[k + 3] - at[k]), at[k + 1] + s * (at[k + 4] - at[k + 1])]); return out; });
    const crowd = b => (free(b) ? 0 : 1e6) + curves.reduce((s, [x, y]) => s + (x > b[0] && x < b[2] && y > b[1] && y < b[3]), 0);
    for (const l of this.visible('points')) l.names.forEach((name, k) => {
      if (!name.length) return; const [x, y] = this.place(l.points.slice(3 * k, 3 * k + 3)), [dx, dy] = l.offsets[k], w = labelWidth(c, name, 13, true), a = Math.abs(dx), b = dy + 4;
      const boxes = [[dx, -b], [-dx, -b], [dx, b + 4], [-dx, b + 4]].map(([p, q]) => { const left = p < 0 ? x + p - w : x + p; return [left, y + q - 8, left + w, y + q + 8]; }); boxes.push([x + a, y - b - 25, x + a + w, y - b - 9]);
      const crowds = boxes.map(crowd), few = crowds.findIndex(n => n < 2), box = boxes[few < 0 ? crowds.indexOf(Math.min(...crowds)) : few], behind = this.covered([x, y, this.place(l.points.slice(3 * k, 3 * k + 3))[2]]); taken.push(box); c.globalAlpha = behind ? 0.5 : 1;
      if (behind) { c.beginPath(); c.arc(x, y, 4, 0, 7); c.lineWidth = 1.6; c.strokeStyle = l.color; c.stroke(); }
      drawLabel(c, name, box[0], box[1] + 8, { size: 13, color: INK, halo: !behind, bold: true }); c.globalAlpha = 1;
    });
    for (const [node, strong] of [[this.node, true], [this.hover, false]]) {
      const k = node === null ? -1 : this.placeOf(node); if (k < 0) continue;
      const p = this.place(this.layers[0].points.slice(3 * k, 3 * k + 3)); c.beginPath(); c.arc(p[0], p[1], 7.5, 0, 7); if (this.covered(p)) c.setLineDash([3, 3]); else { c.lineWidth = 4; c.strokeStyle = '#ffffffd0'; c.stroke(); }
      c.lineWidth = 2; c.strokeStyle = strong ? '#234fc6' : '#181f2b'; c.stroke(); c.setLineDash([]);
    }
  }

  // ---- nodes ----
  /** Nodes are numbered as in the table of the samples: (i, j) of the parameters, or i for a curve. */
  keyOf(k) { const l = this.layers[0]; return l.type === 'patch' ? `${l.nodes[2 * k]},${l.nodes[2 * k + 1]}` : String(l.nodes[k]); }
  placeOf(node) { this.places ??= new Map(Array.from({ length: this.layers[0].points.length / 3 }, (_, k) => [this.keyOf(k), k])); return this.places.get(node) ?? -1; }
  /** The node that is drawn near a place on the screen. If several are, the nearest to the viewer. */
  nodeAt(x, y) {
    if (!this.frame || !this.shown.has(this.layers[0].id)) return null;
    const at = this.projected(this.layers[0]); let best = -1, value = -Infinity;
    for (let k = 0; k < at.length / 3; k++) { const d = Math.hypot(at[3 * k] - x, at[3 * k + 1] - y); if (d < 13 && at[3 * k + 2] / this.reach - 0.02 * d > value) { value = at[3 * k + 2] / this.reach - 0.02 * d; best = k; } }
    return best < 0 ? null : this.keyOf(best);
  }
  choose(node) { this.node = node; this.redraw(); }

  // ---- mouse, touch and keyboard ----
  listen() {
    const h = this.host, pointers = new Map(); let moved = 0, apart = 0;
    const local = e => { const r = h.getBoundingClientRect(); return [e.clientX - r.left, e.clientY - r.top]; }, spread = () => { const [a, b] = [...pointers.values()]; return Math.hypot(a[0] - b[0], a[1] - b[1]); };
    h.addEventListener('pointerdown', e => { if (e.button) return; h.setPointerCapture(e.pointerId); pointers.set(e.pointerId, local(e)); moved = 0; if (pointers.size === 2) apart = spread(); });
    h.addEventListener('pointermove', e => {
      const p = local(e), q = pointers.get(e.pointerId);
      if (!q) { const node = this.nodeAt(...p); if (node !== this.hover) { this.hover = node; this.redraw(); this.picked(node, false); } return; }
      const [dx, dy] = [p[0] - q[0], p[1] - q[1]]; pointers.set(e.pointerId, p); moved += Math.abs(dx) + Math.abs(dy);
      if (pointers.size === 2) { const s = spread(); this.magnify(s / (apart || s), p); apart = s; } else if (e.shiftKey) this.move(dx, dy); else this.turn(-0.4 * dx, 0.4 * dy);
    });
    for (const name of ['pointerup', 'pointercancel']) h.addEventListener(name, e => { if (!pointers.delete(e.pointerId) || name !== 'pointerup' || moved > 5) return; const node = this.nodeAt(...local(e)); if (node !== null) { this.choose(node); this.picked(node, true); } });
    h.addEventListener('pointerleave', () => { if (this.hover !== null) { this.hover = null; this.redraw(); this.picked(null, false); } });
    // The wheel moves the page unless the figure has the focus or Ctrl is held.
    h.addEventListener('wheel', e => { if (document.activeElement !== h && !e.ctrlKey) return; e.preventDefault(); this.magnify(Math.exp(-clamp(e.deltaY, -120, 120) / 420), local(e)); }, { passive: false });
    h.addEventListener('keydown', e => {
      if (e.ctrlKey || e.metaKey || e.altKey) return;
      const s = e.shiftKey, act = { ArrowLeft: () => s ? this.move(-24, 0) : this.turn(6, 0), ArrowRight: () => s ? this.move(24, 0) : this.turn(-6, 0), ArrowUp: () => s ? this.move(0, -24) : this.turn(0, 6), ArrowDown: () => s ? this.move(0, 24) : this.turn(0, -6),
        '+': () => this.magnify(1.2), '=': () => this.magnify(1.2), '-': () => this.magnify(1 / 1.2), _: () => this.magnify(1 / 1.2), Home: () => this.reset() }[e.key];
      if (act) { e.preventDefault(); act(); }
    });
  }

  /** The figure as a picture on white, with its title and legend, `factor` times as large as on the screen. It gets wider if the legend needs it. */
  picture(title, legend, factor = 2) {
    const node = this.node; this.node = null; this.hover = null; cancelAnimationFrame(this.request); this.draw(factor);
    const { w, h } = this.frame, rows = [], lines = [], entries = legend.map(e => ({ ...e, key: keyWidth(e) + 10, wide: keyWidth(e) + 10 + labelWidth(measure, e.text, 13) })), width = Math.max(w, ...entries.map(e => e.wide + 36)); let x = 24;
    for (const e of entries) { if (!rows.length || x + e.wide > width - 12) { rows.push([]); x = 24; } rows.at(-1).push({ ...e, x }); x += e.wide + 22; }
    for (const word of title.split(' ')) { const longer = lines.length ? `${lines.at(-1)} ${word}` : word; if (lines.length && labelWidth(measure, [[longer, 'text']], 18, true) <= width - 48) lines[lines.length - 1] = longer; else lines.push(word); }
    const top = 22 + 24 * lines.length, out = document.createElement('canvas'); out.width = Math.round(width * factor); out.height = Math.round((top + h + 26 * rows.length + 12) * factor); const c = out.getContext('2d'); c.scale(factor, factor);
    c.fillStyle = '#fff'; c.fillRect(0, 0, width, out.height / factor); for (const layer of this.canvases) c.drawImage(layer, (width - w) / 2, top, w, h);
    lines.forEach((s, k) => drawLabel(c, [[s, 'text']], 24, 26 + 24 * k, { size: 18, color: INK, bold: true }));
    rows.forEach((r, k) => r.forEach(e => { const y = top + h + 13 + 26 * k; drawKey(c, e, e.x, y); drawLabel(c, e.text, e.x + e.key, y, { size: 13, color: INK }); }));
    this.node = node; this.redraw(); return out;
  }
}

const measure = document.createElement('canvas').getContext('2d');
/** The numbers at the two ends of a colour bar with their widths. */
const ends = bar => bar.range.map(x => { const s = numberText(x, 3); measure.font = `12px ${FONT}`; return [s, measure.measureText(s).width]; });
/** The width of the sign of a legend entry. */
export const keyWidth = e => e.bar ? ends(e.bar).reduce((s, [, w]) => s + w, 96) : 22;
/** The sign of a legend entry: a colour bar between its two numbers, a patch, a line, an arrow or a mark. */
export function drawKey(c, e, x, y) {
  c.save(); c.lineWidth = 1; c.fillStyle = e.color; c.strokeStyle = e.color;
  const circle = (r, fill) => { c.beginPath(); c.arc(x + 11, y, r, 0, 7); c.fillStyle = fill; c.fill(); }, box = (r, fill) => { c.fillStyle = fill; c.fillRect(x + 11 - r, y - r, 2 * r, 2 * r); };
  if (e.bar) {
    const [[low, a], [high]] = ends(e.bar), left = x + a + 6, g = c.createLinearGradient(left, 0, left + 84, 0), n = e.bar.colors.length; e.bar.colors.forEach((color, k) => g.addColorStop(n === 1 ? 0 : k / (n - 1), color)); c.fillStyle = g; c.fillRect(left, y - 6, 84, 12);
    c.fillStyle = TEXT; c.font = `12px ${FONT}`; c.textBaseline = 'middle'; c.textAlign = 'left'; c.fillText(low, x, y); c.fillText(high, left + 90, y);
  } else if (e.kind === 'patch') { c.fillRect(x, y - 6, 22, 12); c.strokeStyle = FRAME; c.strokeRect(x, y - 6, 22, 12); }
  else if (e.kind === 'line') { c.lineWidth = 3; c.beginPath(); c.moveTo(x, y); c.lineTo(x + 22, y); c.stroke(); }
  else if (e.kind === 'arrow') { c.beginPath(); [[0, -1.3], [13, -1.3], [13, -5], [22, 0], [13, 5], [13, 1.3], [0, 1.3]].forEach(([a, b], k) => k ? c.lineTo(x + a, y + b) : c.moveTo(x + a, y + b)); c.fill(); }
  else if (e.kind === 'open_end') { circle(5.5, e.color); circle(3.5, '#fff'); } else if (e.kind === 'excluded') { box(5.2, e.color); box(3.2, '#fff'); }
  else if (e.kind === 'exit') { c.beginPath(); [[11, -7], [17, 0], [11, 7], [5, 0]].forEach(([a, b], k) => k ? c.lineTo(x + a, y + b) : c.moveTo(x + a, y + b)); c.fill(); }
  else if (e.kind === 'unresolved') { c.lineWidth = 2.6; c.beginPath(); c.moveTo(x + 7, y - 4); c.lineTo(x + 15, y + 4); c.moveTo(x + 15, y - 4); c.lineTo(x + 7, y + 4); c.stroke(); } else circle(e.kind === 'isolated' ? 3.4 : 4.8, e.color);
  c.restore();
}
