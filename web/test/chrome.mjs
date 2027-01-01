// A small driver for Chrome, Edge or Chromium through the DevTools protocol. It needs Node 22 and an installed
// browser, and no other package. The browser runs without a window, with an empty profile of its own, and
// can reach this computer only.
import { spawn } from 'node:child_process';
import { existsSync, mkdtempSync, readFileSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';

const PLACES = [process.env.CALCULATOR_BROWSER, 'C:/Program Files/Google/Chrome/Application/chrome.exe', 'C:/Program Files (x86)/Google/Chrome/Application/chrome.exe', 'C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe', 'C:/Program Files/Microsoft/Edge/Application/msedge.exe',
  '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome', '/Applications/Chromium.app/Contents/MacOS/Chromium', '/usr/bin/google-chrome', '/usr/bin/google-chrome-stable', '/usr/bin/chromium', '/usr/bin/chromium-browser', '/usr/bin/microsoft-edge'];
export const findBrowser = () => PLACES.find(p => p && existsSync(p));
export const pause = ms => new Promise(done => setTimeout(done, ms));

export async function launch({ webgl = true } = {}) {
  const profile = mkdtempSync(join(tmpdir(), 'diffgeojl-browser-'));
  const process_ = spawn(findBrowser(), ['--headless=new', '--remote-debugging-port=0', `--user-data-dir=${profile}`, '--no-first-run', '--no-default-browser-check', '--disable-extensions', '--disable-background-networking', '--disable-component-update', '--disable-sync', '--mute-audio', '--hide-scrollbars',
    '--host-resolver-rules=MAP * ~NOTFOUND , EXCLUDE 127.0.0.1', ...(webgl ? ['--use-angle=swiftshader', '--enable-unsafe-swiftshader'] : ['--disable-3d-apis']), 'about:blank'], { stdio: 'ignore' });
  const file = join(profile, 'DevToolsActivePort'); for (let k = 0; !existsSync(file) || !readFileSync(file, 'utf8').includes('\n'); k++) { if (k > 300) throw new Error('the browser does not start'); await pause(50); }
  const [port, path] = readFileSync(file, 'utf8').trim().split('\n'), socket = new WebSocket(`ws://127.0.0.1:${port}${path}`), open = new Map(), listeners = []; let number = 0;
  await new Promise((done, failed) => { socket.onopen = done; socket.onerror = () => failed(new Error('no connection to the browser')); });
  socket.onmessage = ({ data }) => { const m = JSON.parse(data); if (m.id) { const { done, failed } = open.get(m.id); open.delete(m.id); m.error ? failed(new Error(m.error.message)) : done(m.result); } else listeners.forEach(f => f(m)); };
  const send = (method, params = {}, sessionId) => new Promise((done, failed) => { open.set(++number, { done, failed }); socket.send(JSON.stringify({ id: number, method, params, sessionId })); });
  return {
    /** A page in a context of its own, which shares nothing with other pages. */
    async page({ width = 1440, height = 1000, scale = 1, downloads = null } = {}) {
      const { browserContextId } = await send('Target.createBrowserContext'), { targetId } = await send('Target.createTarget', { url: 'about:blank', browserContextId, width, height }), { sessionId } = await send('Target.attachToTarget', { targetId, flatten: true });
      const page = new Page((method, params) => send(method, params, sessionId), { requests: [], errors: [] }); page.dispose = () => send('Target.disposeBrowserContext', { browserContextId });
      listeners.push(m => {
        if (m.sessionId !== sessionId) return;
        if (m.method === 'Network.requestWillBeSent') page.requests.push(m.params.request.url); if (m.method === 'Runtime.exceptionThrown') page.errors.push(m.params.exceptionDetails.exception?.description ?? m.params.exceptionDetails.text);
        if (m.method === 'Log.entryAdded' && m.params.entry.level === 'error') page.errors.push(`${m.params.entry.text} ${m.params.entry.url ?? ''}`);
      });
      for (const domain of ['Page', 'Runtime', 'Network', 'Log']) await page.send(`${domain}.enable`); await page.size(width, height, scale);
      if (downloads) await send('Browser.setDownloadBehavior', { behavior: 'allow', browserContextId, downloadPath: downloads });
      return page;
    },
    async close() { try { await Promise.race([send('Browser.close'), pause(2000)]); } catch { /* it is gone */ } socket.close(); process_.kill(); for (let k = 0; k < 40; k++) { try { rmSync(profile, { recursive: true, force: true }); return; } catch { await pause(100); } } },
  };
}

class Page {
  constructor(send, more) { this.send = send; Object.assign(this, more); }
  size(width, height, deviceScaleFactor = 1) { return this.send('Emulation.setDeviceMetricsOverride', { width, height, deviceScaleFactor, mobile: false }); }
  async open(url) { await this.send('Page.navigate', { url }); await this.wait('document.readyState === "complete"'); }
  /** The value of an expression in the page. */
  async get(expression) {
    const { result, exceptionDetails: e } = await this.send('Runtime.evaluate', { expression, awaitPromise: true, returnByValue: true, userGesture: true });
    if (e) throw new Error(`${e.exception?.description ?? e.text} in ${expression.slice(0, 200)}`); return result.value;
  }
  async wait(expression, seconds = 90) { for (const end = Date.now() + 1000 * seconds; ; await pause(40)) { let x; try { x = await this.get(expression); } catch (e) { if (Date.now() > end) throw e; } if (x) return x; if (Date.now() > end) throw new Error(`no result in ${seconds} s: ${expression.slice(0, 200)}`); } }
  /** The middle of an element on the screen. The page remembers what the next press meets, if it is not this element. */
  async place(selector) { const p = await this.get(`(() => { const x = document.querySelector(${JSON.stringify(selector)}); if (!x) return null; x.scrollIntoView({ block: 'center' }); window.met = 'nothing'; addEventListener('mousedown', e => { window.met = x.contains(e.target) ? '' : e.target.outerHTML.slice(0, 100); }, { capture: true, once: true }); const r = x.getBoundingClientRect(); return [r.x + r.width / 2, r.y + r.height / 2]; })()`); if (!p) throw new Error(`there is no ${selector}`); return p; }
  mouse(type, x, y, more = {}) { return this.send('Input.dispatchMouseEvent', { type, x, y, button: type === 'mouseMoved' && !more.buttons ? 'none' : 'left', clickCount: type === 'mouseMoved' ? 0 : 1, ...more }); }
  /** Press a button or a field once. If it has moved in the meantime the press misses it, and this is an error. */
  async click(selector) { const [x, y] = await this.place(selector); await this.mouse('mouseMoved', x, y); await this.mouse('mousePressed', x, y); const met = await this.get('window.met'); await this.mouse('mouseReleased', x, y); if (met) throw new Error(`the press on ${selector} met ${met}`); }
  async drag(selector, dx, dy) { const [x, y] = await this.place(selector); await this.mouse('mousePressed', x, y); for (let k = 1; k <= 8; k++) await this.mouse('mouseMoved', x + k * dx / 8, y + k * dy / 8, { buttons: 1 }); await this.mouse('mouseReleased', x + dx, y + dy); }
  async key(key, { code = key, shift = false, text } = {}) { const p = { key, code, modifiers: shift ? 8 : 0, windowsVirtualKeyCode: { Tab: 9, Enter: 13, Escape: 27, Home: 36, ArrowLeft: 37, ArrowUp: 38, ArrowRight: 39, ArrowDown: 40, ' ': 32 }[key] ?? key.toUpperCase().charCodeAt(0) }; await this.send('Input.dispatchKeyEvent', { type: text ? 'keyDown' : 'rawKeyDown', ...p, text }); await this.send('Input.dispatchKeyEvent', { type: 'keyUp', ...p }); }
  /** Replace the text of a field as a person would. */
  async type(selector, text) { await this.click(selector); await this.get(`document.querySelector(${JSON.stringify(selector)}).select()`); if (text) await this.send('Input.insertText', { text }); else await this.key('Backspace', { code: 'Backspace' }); }
  async choose(selector, value) { await this.get(`(() => { const x = document.querySelector(${JSON.stringify(selector)}); x.value = ${JSON.stringify(value)}; x.dispatchEvent(new Event('change', { bubbles: true })); })()`); }
  async file(selector, path) { const { root } = await this.send('DOM.getDocument'), { nodeId } = await this.send('DOM.querySelector', { nodeId: root.nodeId, selector }); await this.send('DOM.setFileInputFiles', { nodeId, files: [path] }); }
  async screenshot(full = false) { const { data } = await this.send('Page.captureScreenshot', { format: 'png', captureBeyondViewport: full, ...(full ? { clip: { x: 0, y: 0, ...(await this.get('({ width: document.documentElement.scrollWidth, height: document.documentElement.scrollHeight })')), scale: 1 } } : {}) }); return Buffer.from(data, 'base64'); }
}
