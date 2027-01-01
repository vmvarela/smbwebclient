// Native Chrome downloads against the same disposable Samba share as e2e.sh.
import assert from 'node:assert/strict';
import { spawn } from 'node:child_process';
import { createHash } from 'node:crypto';
import { once } from 'node:events';
import { createReadStream, existsSync, readFileSync, mkdtempSync, rmSync, statSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { setTimeout as sleep } from 'node:timers/promises';

const [base, server, user, password, expectedHash] = process.argv.slice(2);
const profile = mkdtempSync(join(tmpdir(), 'smbwebclient-browser-'));
const chrome = spawn(process.env.CHROME_BIN || 'google-chrome', [
  '--headless', '--no-sandbox', '--disable-dev-shm-usage', '--no-first-run',
  '--remote-debugging-port=0', '--user-data-dir=' + profile, 'about:blank'
], { stdio: 'ignore' });

async function until(check) {
  const deadline = Date.now() + 60000;
  while (Date.now() < deadline) {
    const value = await check();
    if (value) return value;
    await sleep(20);
  }
  throw new Error('Timed out waiting for browser state');
}

try {
  const activePort = join(profile, 'DevToolsActivePort');
  await until(() => existsSync(activePort));
  const [port, endpoint] = readFileSync(activePort, 'utf8').trim().split('\n');
  const ws = new WebSocket('ws://127.0.0.1:' + port + endpoint);
  await once(ws, 'open', { signal: AbortSignal.timeout(10000) });
  let seq = 0;
  const events = [];
  ws.onmessage = ({ data }) => events.push(JSON.parse(data));
  async function send(method, params = {}, sessionId) {
    const id = ++seq;
    ws.send(JSON.stringify({ id, method, params, sessionId }));
    const { result, error } = await until(() => events.find(e => e.id === id));
    assert(!error, error?.message);
    return result;
  }
  const { targetId } = await send('Target.createTarget', { url: base });
  const { sessionId } = await send('Target.attachToTarget', { targetId, flatten: true });
  async function evaluate(expression) {
    const { result, exceptionDetails } = await send('Runtime.evaluate',
      { expression, returnByValue: true, userGesture: true }, sessionId);
    if (exceptionDetails) throw new Error(exceptionDetails.text);
    return result.value;
  }
  await until(() => evaluate("document.readyState === 'complete' && !!document.querySelector('#login-btn')"));
  const values = JSON.stringify({ server, user, password });
  await evaluate(`for (const [key, value] of Object.entries(${values})) document.getElementById(key).value = value;
    document.getElementById('login-btn').click();`);
  await until(() => evaluate("!!document.querySelector('[data-share=src]') && document.querySelector('#list-wrap').getAttribute('aria-busy') === 'false'"));
  await evaluate("document.querySelector('[data-share=src]').click()");
  await until(() => evaluate(`!!document.querySelector('tr[data-entry-name="browser-large.bin"]')`));
  await send('Browser.setDownloadBehavior', { behavior: 'allowAndName', downloadPath: profile, eventsEnabled: true });
  async function download(name, cancel = false) {
    events.length = 0;
    await evaluate(`document.querySelector('tr[data-entry-name="${name}"]').click();
      document.getElementById('btn-download').click();`);
    const started = await until(() => events.find(e => e.method === 'Browser.downloadWillBegin'));
    assert.equal(started.params.url, base + '/api/download');
    assert.equal(started.params.suggestedFilename, name);
    const guid = started.params.guid;
    if (cancel) await send('Browser.cancelDownload', { guid });
    await until(() => events.find(e => e.method === 'Browser.downloadProgress' &&
      e.params.guid === guid && e.params.state === (cancel ? 'canceled' : 'completed')));
    return join(profile, guid);
  }
  const large = await download('browser-large.bin');
  const hash = createHash('sha256');
  for await (const chunk of createReadStream(large)) hash.update(chunk);
  assert.equal(hash.digest('hex'), expectedHash);
  assert.equal(statSync(await download('browser-empty.txt')).size, 0);
  await download('browser-large.bin', true);
  await evaluate("document.getElementById('btn-refresh').click()");
  await until(() => evaluate(`!!document.querySelector('tr[data-entry-name="browser-large.bin"]') && document.querySelector('#list-wrap').getAttribute('aria-busy') === 'false'`));
  assert.equal(await evaluate('location.origin'), base);
  console.log(`Native browser downloads: SHA-256, zero bytes, cancellation PASS; ${(await send('Browser.getVersion')).product}`);
  ws.close();
} finally {
  chrome.kill();
  if (chrome.exitCode === null && chrome.signalCode === null) await once(chrome, 'exit');
  rmSync(profile, { recursive: true, force: true, maxRetries: 10 });
}
