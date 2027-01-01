// Calls to the service. Every page gets its own key. Only this key opens its calculations, and they are
// forgotten when the page is closed.
let key = '';

export class ServiceError extends Error {
  constructor(status, message, issues = []) { super(message); this.status = status; this.issues = issues; }
}
async function call(path, options = {}) {
  let r;
  try { r = await fetch(path, { ...options, cache: 'no-store', headers: key ? { 'X-DiffGeoJl-Key': key } : {} }); } catch (e) {
    if (e.name === 'AbortError') throw e;
    throw new ServiceError(0, 'The service does not answer. Check that its window is still open.');
  }
  if (r.ok) return r;
  const x = await r.json().catch(() => ({})); throw new ServiceError(r.status, x.error ?? `The service answered with the status ${r.status}.`, x.issues ?? []);
}
export const info = async () => (await call('/api/info')).json();
const newKey = async () => { key = (await (await call('/api/session', { method: 'POST' })).json()).key; };
export async function connect() {
  await newKey();
  addEventListener('pagehide', () => { fetch('/api/session', { method: 'DELETE', keepalive: true, headers: { 'X-DiffGeoJl-Key': key } }).catch(() => {}); });
  addEventListener('pageshow', e => { if (e.persisted) location.reload(); });
  return (await call('/api/presets')).json();
}
/** Hand in a request or a saved file. Returns the identifier of the job. A key that has expired is replaced once. */
export async function submit(task, body) {
  const send = async () => (await (await call(`/api/jobs?task=${task}`, { method: 'POST', body })).json()).id;
  try { return await send(); } catch (e) { if (e.status !== 401) throw e; await newKey(); return send(); }
}
export const cancel = id => call(`/api/jobs/${id}`, { method: 'DELETE' }).catch(() => {});
/** The news of a job until it ends. Each answer holds the parts that were calculated since the last one. */
export async function* follow(id, signal) {
  for (let since = 0, x; ; since = x.next) {
    x = await (await call(`/api/jobs/${id}?since=${since}&wait=15`, { signal })).json(); yield x;
    if (x.status !== 'queued' && x.status !== 'running') return;
  }
}
/** Add a part to a record. `results.points` names a place, and a name with a final + appends to a list. */
export function assemble(record, name, value) {
  const path = name.replace(/\+$/, '').split('.'), last = path.pop(), at = path.reduce((x, k) => x[k] ??= {}, record);
  if (name.endsWith('+')) (at[last] ??= []).push(value); else at[last] = value;
}
/** Save a file of a calculation. `view` adds the picture of the browser to the archive. */
export async function download(id, name, view) {
  const r = name === 'archive' ? await call(`/api/jobs/${id}/archive`, { method: 'POST', body: view ? JSON.stringify(view) : '' }) : await call(`/api/jobs/${id}/files/${name}`);
  save(await r.blob(), /filename="([^"]+)"/.exec(r.headers.get('Content-Disposition') ?? '')?.[1] ?? 'result');
}
export function save(blob, name) {
  const a = document.createElement('a'); a.href = URL.createObjectURL(blob); a.download = name; document.body.append(a); a.click(); a.remove(); setTimeout(() => URL.revokeObjectURL(a.href), 20_000);
}
