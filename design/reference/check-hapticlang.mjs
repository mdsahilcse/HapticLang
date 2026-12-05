import { spawn } from 'node:child_process';
import { mkdtemp, readFile, writeFile, rm } from 'node:fs/promises';
import { join } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';
import { setTimeout as pause } from 'node:timers/promises';
import assert from 'node:assert/strict';

const work = fileURLToPath(new URL('.', import.meta.url));
const preview = pathToFileURL(join(work, 'hapticlang-preview.html')).href;
const profile = await mkdtemp(join(work, 'hapticlang-chrome-'));
const chrome = spawn('/Applications/Google Chrome.app/Contents/MacOS/Google Chrome', [
  '--headless', '--no-first-run', '--disable-site-isolation-trials', '--remote-debugging-port=0', `--user-data-dir=${profile}`, 'about:blank',
], { stdio: 'ignore' });
let socket;

try {
  let port;
  for (let attempt = 0; attempt < 40 && !port; attempt++) {
    await pause(100);
    try { [port] = (await readFile(join(profile, 'DevToolsActivePort'), 'utf8')).split('\n'); } catch {}
  }
  const targets = await (await fetch(`http://127.0.0.1:${port}/json/list`)).json();
  socket = new WebSocket(targets.find(page => page.type === 'page').webSocketDebuggerUrl);
  await new Promise(resolve => socket.addEventListener('open', resolve, { once: true }));
  let id = 0;
  const pending = new Map();
  const errors = [];
  socket.onmessage = ({ data }) => {
    const response = JSON.parse(data);
    if (response.method === 'Runtime.exceptionThrown') errors.push(response.params.exceptionDetails.text);
    const callback = pending.get(response.id);
    if (callback) {
      pending.delete(response.id);
      callback(response);
    }
  };
  const send = (method, params = {}) => new Promise((resolve, reject) => {
    const requestId = ++id;
    pending.set(requestId, response => response.error ? reject(response.error) : resolve(response.result));
    socket.send(JSON.stringify({ id: requestId, method, params }));
  });
  await send('Page.enable');
  await send('Runtime.enable');
  let context;
  async function evaluate(expression) {
    const result = await send('Runtime.evaluate', { expression, contextId: context, returnByValue: true });
    assert.equal(result.exceptionDetails, undefined, JSON.stringify(result.exceptionDetails));
    return result.result.value;
  }
  async function assertLayout(width) {
    const layout = await evaluate(`({ overflow: document.documentElement.scrollWidth > innerWidth, width: innerWidth, device: document.querySelector('.hl-device').getBoundingClientRect().width })`);
    assert.equal(layout.width, width - 32);
    assert(!layout.overflow);
    assert(layout.device <= layout.width);
  }
  async function screenshot(name) {
    const image = await send('Page.captureScreenshot', { format: 'png' });
    await writeFile(join(work, `hapticlang-${name}.png`), Buffer.from(image.data, 'base64'));
  }
  const click = selector => evaluate(`document.querySelector(${JSON.stringify(selector)}).click()`);
  for (const [width, scheme] of [[736, 'light'], [352, 'dark']]) {
    await send('Emulation.setDeviceMetricsOverride', { width, height: 625, deviceScaleFactor: 1, mobile: false });
    await send('Emulation.setEmulatedMedia', { features: [{ name: 'prefers-color-scheme', value: scheme }] });
    const navigation = await send('Page.navigate', { url: preview });
    assert.equal(navigation.errorText, undefined, JSON.stringify(navigation));
    let frameTree;
    for (let attempt = 0; attempt < 30; attempt++) {
      await pause(100);
      ({ frameTree } = await send('Page.getFrameTree'));
      if (frameTree.childFrames?.[0]?.frame.url === 'about:srcdoc') break;
    }
    assert(frameTree.childFrames?.[0], JSON.stringify(frameTree));
    const frameId = frameTree.childFrames[0].frame.id;
    context = (await send('Page.createIsolatedWorld', { frameId, worldName: 'hapticlang-check' })).executionContextId;
    assert.equal(await evaluate("document.querySelector('h2').textContent"), 'Learn the signals');
    await assertLayout(width);
    await screenshot(`${scheme}-learn`);
    await click('[data-action="calibrate"]');
    await click('[data-value="Spaced"]');
    assert.equal(await evaluate(`document.querySelector('[data-value="Spaced"]').getAttribute('aria-pressed')`), 'true');
    await click('[data-action="learn"]');
    await click('[data-action="start"]');
    assert.equal(await evaluate("document.querySelector('.hl-kicker').textContent"), 'Cue 1 / 8');
    assert.equal(await evaluate("document.querySelector('[data-action=submit]').disabled"), true);
    await assertLayout(width);
    await screenshot(`${scheme}-decode`);
  }
  for (let index = 0; index < 8; index++) {
    await click('[data-action="play"]');
    const expected = await evaluate(`(() => {
      const pulses = [...document.querySelectorAll('.hl-on')].map(node => parseFloat(node.style.width));
      return { direction: pulses[0] < pulses[1] ? 'Left' : 'Right', timing: pulses.length === 4 ? 'Now' : 'Soon' };
    })()`);
    for (let attempt = 0; attempt < 30; attempt++) {
      if (!(await evaluate("document.querySelector('[data-field=direction]').disabled"))) break;
      await pause(75);
    }
    await click(`[data-value="${expected.direction}"]`);
    await click(`[data-value="${index === 0 ? (expected.timing === 'Now' ? 'Soon' : 'Now') : expected.timing}"]`);
    assert.equal(await evaluate("document.querySelector('[data-action=submit]').disabled"), false);
    await click('[data-action="submit"]');
  }
  assert.equal(await evaluate("document.querySelector('.hl-score').textContent"), '7 / 8');
  assert.deepEqual(await evaluate("[...document.querySelectorAll('.hl-summary dd')].map(node => node.textContent)"), ['8 / 8', '7 / 8']);
  await assertLayout(352);
  await screenshot('dark-results');
  assert.deepEqual(errors, []);
  console.log('Verified rendered learn, calibration, decode, and results states in Chrome. Checked 736px light and 320px inner-width dark layouts, and a complete eight-round scoring flow.');
} finally {
  socket?.close();
  chrome.kill();
  await pause(750);
  await rm(profile, { recursive: true, force: true });
}
