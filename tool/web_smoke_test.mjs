// Opens a release web build in headless Chrome and fails when it does not
// start, breaks its Content Security Policy, asks another host for anything or
// does not reopen offline. No dependencies; needs Chrome and a build that
// tool/add_csp.mjs has been run on:
//   node --test tool/web_smoke_test.mjs
// WEB_BUILD overrides build/web, and CHROME the browser's path.
import assert from 'node:assert/strict';
import { spawn } from 'node:child_process';
import { existsSync, mkdtempSync, readFileSync, rmSync, statSync } from 'node:fs';
import { createServer } from 'node:http';
import { tmpdir } from 'node:os';
import { extname, join, resolve, sep } from 'node:path';
import { after, before, test } from 'node:test';
import { setTimeout as sleep } from 'node:timers/promises';

const root = resolve(process.env.WEB_BUILD ?? 'build/web');
const index = readFileSync(join(root, 'index.html'), 'utf8');
const base = /<base href="([^"]*)">/.exec(index)[1];

const types = {
  '.html': 'text/html; charset=utf-8',
  '.js': 'text/javascript',
  '.mjs': 'text/javascript',
  '.json': 'application/json',
  '.wasm': 'application/wasm',
  '.png': 'image/png',
};

function serve() {
  const server = createServer((request, response) => {
    const path = decodeURIComponent(new URL(request.url, 'http://localhost').pathname);
    const name = path.startsWith(base) ? path.slice(base.length) || 'index.html' : '';
    const file = resolve(root, name);
    if (!name || !file.startsWith(root + sep) || !existsSync(file) || !statSync(file).isFile()) {
      response.writeHead(404).end();
      return;
    }
    response.writeHead(200, {
      'Content-Type': types[extname(file)] ?? 'application/octet-stream',
    });
    response.end(readFileSync(file));
  });
  return new Promise((done) => server.listen(0, '127.0.0.1', () => done(server)));
}

function findChrome() {
  const found = [
    process.env.CHROME,
    '/usr/bin/google-chrome',
    '/usr/bin/chromium',
    '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome',
    `${process.env.PROGRAMFILES}\\Google\\Chrome\\Application\\chrome.exe`,
  ].find((path) => path && existsSync(path));
  assert.ok(found, 'Chrome was not found; set CHROME to its path');
  return found;
}

/** Chrome's DevTools protocol over pipes: NUL-separated JSON on fds 3 and 4. */
class Browser {
  constructor() {
    this.profile = mkdtempSync(join(tmpdir(), 'matriks-smoke-'));
    this.process = spawn(
      findChrome(),
      [
        '--headless=new',
        '--remote-debugging-pipe',
        '--no-first-run',
        '--disable-gpu',
        '--enable-unsafe-swiftshader',
        '--window-size=1280,900',
        `--user-data-dir=${this.profile}`,
        'about:blank',
      ],
      { stdio: ['ignore', 'ignore', 'ignore', 'pipe', 'pipe'] },
    );
    this.exited = new Promise((done) => this.process.once('exit', done));
    this.calls = new Map();
    this.exited.then((code) => {
      for (const { fail } of this.calls.values()) fail(new Error(`Chrome exited with ${code}`));
    });
    // A write to a browser that is gone; the pending call reports it.
    this.process.stdio[3].on('error', () => {});
    this.events = [];
    this.nextId = 0;
    let buffer = '';
    this.process.stdio[4].setEncoding('utf8').on('data', (chunk) => {
      const messages = (buffer + chunk).split('\0');
      buffer = messages.pop();
      for (const message of messages) this.receive(JSON.parse(message));
    });
  }

  receive({ id, result, error, method, params }) {
    if (id === undefined) {
      this.events.push({ method, params });
      return;
    }
    const { done, fail } = this.calls.get(id);
    this.calls.delete(id);
    if (error) fail(new Error(error.message));
    else done(result);
  }

  send(method, params = {}) {
    const id = ++this.nextId;
    const message = { id, method, params, sessionId: this.session };
    return new Promise((done, fail) => {
      this.calls.set(id, { done, fail });
      this.process.stdio[3].write(`${JSON.stringify(message)}\0`);
    });
  }

  async openPage() {
    const { targetId } = await this.send('Target.createTarget', { url: 'about:blank' });
    const { sessionId } = await this.send('Target.attachToTarget', { targetId, flatten: true });
    this.session = sessionId;
    await this.send('Page.enable');
    await this.send('Runtime.enable');
    await this.send('Network.enable');
    // Runs before the page's own scripts and is not subject to its policy.
    await this.send('Page.addScriptToEvaluateOnNewDocument', {
      source: `window.violations = [];
        document.addEventListener('securitypolicyviolation', (event) =>
          window.violations.push(event.effectiveDirective + ' ' + event.blockedURI));`,
    });
  }

  async evaluate(expression) {
    const { result, exceptionDetails } = await this.send('Runtime.evaluate', {
      expression,
      awaitPromise: true,
      returnByValue: true,
    });
    if (exceptionDetails) throw new Error(JSON.stringify(exceptionDetails));
    return result.value;
  }

  /** Loads the app and returns once its first frame has replaced the startup text. */
  async open(url) {
    this.events.length = 0;
    await this.send('Page.navigate', { url });
    await this.until(
      `location.href.startsWith(${JSON.stringify(url)}) && document.readyState === 'complete'
        && !document.getElementById('startup') && !!document.querySelector('flutter-view')`,
      'the app did not start',
    );
  }

  async until(expression, failure) {
    for (const end = Date.now() + 60_000; Date.now() < end; await sleep(200)) {
      // A navigation in progress destroys the context being evaluated in.
      if (await this.evaluate(expression).catch(() => false)) return;
    }
    const text = await this.evaluate('document.body.innerText').catch(() => '');
    assert.fail(`${failure}: ${text} ${JSON.stringify(this.errors())}`);
  }

  errors() {
    return this.events
      .filter(({ method }) => method === 'Runtime.exceptionThrown')
      .map(({ params }) => params.exceptionDetails.exception?.description);
  }

  requests() {
    return this.events
      .filter(({ method }) => method === 'Network.requestWillBeSent')
      .map(({ params }) => params.request.url)
      .filter((url) => /^(https?|wss?):/.test(url));
  }

  async close() {
    this.session = undefined;
    if (this.process.exitCode === null) {
      // Chrome may exit before it answers.
      this.send('Browser.close').catch(() => {});
      await this.exited;
    }
    rmSync(this.profile, { recursive: true, force: true, maxRetries: 10, retryDelay: 200 });
  }
}

let server;
let browser;
let url;

before(
  async () => {
    server = await serve();
    url = `http://127.0.0.1:${server.address().port}${base}`;
    browser = new Browser();
    await browser.openPage();
  },
  { timeout: 60_000 },
);

after(
  async () => {
    server?.closeAllConnections();
    server?.close();
    await browser?.close();
  },
  { timeout: 30_000 },
);

test('the app starts within its policy and asks no other host', { timeout: 150_000 }, async () => {
  await browser.open(url);
  assert.deepEqual(await browser.evaluate('window.violations'), []);
  assert.deepEqual(browser.errors(), []);
  const requests = browser.requests();
  assert.ok(requests.some((request) => request.endsWith('.wasm')), 'CanvasKit was not requested');
  assert.deepEqual(requests.filter((request) => !request.startsWith(new URL(url).origin)), []);
});

test('the policy stops injected scripts, handlers and requests', { timeout: 150_000 }, async () => {
  await browser.evaluate(`(async () => {
    window.injected = [];
    const inline = document.createElement('script');
    inline.textContent = 'window.injected.push("inline script")';
    document.body.append(inline);
    const image = document.createElement('img');
    image.setAttribute('onerror', 'window.injected.push("event handler")');
    image.src = 'data:,';
    document.body.append(image);
    const remote = document.createElement('script');
    remote.src = 'https://example.com/injected.js';
    document.body.append(remote);
    await fetch('https://example.com/collect').catch(() => {});
    await new Promise((done) => setTimeout(done, 500));
  })()`);
  assert.deepEqual(await browser.evaluate('window.injected'), []);
  const violations = await browser.evaluate('window.violations');
  for (const expected of [
    'script-src-elem inline',
    'script-src-attr inline',
    'script-src-elem https://example.com/injected.js',
    'connect-src https://example.com/collect',
  ]) {
    assert.ok(violations.includes(expected), `${expected} not in ${violations}`);
  }
});

test('the app reopens without a network after one visit', { timeout: 150_000 }, async () => {
  await browser.open(url);
  await browser.until(
    `(async () => {
      const wanted = performance.getEntriesByType('resource').map((entry) => entry.name)
        .filter((name) => name.startsWith(document.baseURI));
      const cached = await Promise.all([document.baseURI, ...wanted].map((name) =>
        caches.match(name, { ignoreSearch: true })));
      return !!navigator.serviceWorker.controller && cached.every(Boolean);
    })()`,
    'the offline worker did not store the app',
  );
  server.closeAllConnections();
  await new Promise((done) => server.close(done));
  await browser.open(url);
  assert.deepEqual(await browser.evaluate('window.violations'), []);
});
