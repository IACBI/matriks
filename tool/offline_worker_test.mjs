// Runs web/offline_worker.js against a fake browser. No dependencies:
//   node --test tool/offline_worker_test.mjs
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { test } from 'node:test';
import vm from 'node:vm';

const source = readFileSync(new URL('../web/offline_worker.js', import.meta.url), 'utf8');
const scope = 'https://example.test/matriks/';
const current = /v\d+/.exec(source.match(/const CACHE = .*/)[0])[0];

function worker({ network, names = [] }) {
  const stores = new Map(names.map((name) => [name, new Map()]));
  const open = async (name) => {
    if (!stores.has(name)) stores.set(name, new Map());
    const store = stores.get(name);
    return {
      match: async (key) => store.get(key)?.clone(),
      put: async (key, response) => void store.set(key, response),
    };
  };
  const handlers = {};
  const fetched = [];
  const self = {
    registration: { scope },
    addEventListener: (type, handler) => (handlers[type] = handler),
    skipWaiting() {},
    clients: { claim: async () => {} },
  };
  const caches = {
    open,
    keys: async () => [...stores.keys()],
    delete: async (name) => stores.delete(name),
    match: async (key, { cacheName }) => (await open(cacheName)).match(key),
  };
  const fetch = async (request, options) => {
    fetched.push({ url: request.url, options });
    const result = network(request.url);
    if (result instanceof Error) throw result;
    const { status = 200, body = '', type = 'basic', redirected = false } = result;
    const response = new Response(body, { status, headers: { 'Cache-Control': 'max-age=600' } });
    Object.defineProperties(response, { type: { value: type }, redirected: { value: redirected } });
    return response;
  };
  vm.runInNewContext(source, { self, caches, fetch, URL, Request, Response, Headers });

  /** Dispatches an event and waits for everything it kept alive. */
  async function dispatch(type, event) {
    const waits = [];
    let response;
    handlers[type]({
      ...event,
      waitUntil: (promise) => waits.push(promise),
      respondWith: (promise) => (response = promise),
    });
    const result = await response;
    await Promise.all(waits);
    return result;
  }
  const get = (path, extra = {}) =>
    dispatch('fetch', { request: { method: 'GET', mode: 'no-cors', url: new URL(path, scope).href, ...extra } });
  const stored = () => [...(stores.get(`matriks-offline-${current}`)?.keys() ?? [])];
  return { dispatch, get, fetched, stores, stored };
}

const offline = () => new TypeError('offline');

test('online, the network answers and is revalidated, and the copy is kept', async () => {
  let body = 'old';
  const w = worker({ network: () => ({ body }) });
  const first = await w.get('main.dart.js');
  assert.equal(await first.text(), 'old');
  assert.equal(first.headers.get('Cache-Control'), 'no-cache');
  body = 'new';
  assert.equal(await (await w.get('main.dart.js')).text(), 'new');
  assert.equal(w.fetched[0].options.cache, 'no-cache');
  assert.deepEqual(w.stored(), [`${scope}main.dart.js`]);
});

test('offline, the cached copy answers whatever the query string', async () => {
  let up = true;
  const w = worker({ network: () => (up ? { body: 'app' } : offline()) });
  await w.get('main.dart.js?v=1');
  up = false;
  assert.equal(await (await w.get('main.dart.js?v=2')).text(), 'app');
  await assert.rejects(w.get('never-loaded.js'), /offline/);
});

test('offline, any page of the app opens the start page', async () => {
  let up = true;
  const w = worker({ network: () => (up ? { body: 'start' } : offline()) });
  await w.get('./');
  up = false;
  assert.equal(await (await w.get('deep/link', { mode: 'navigate' })).text(), 'start');
});

test('a server error falls back to the cache, a 404 does not', async () => {
  let status = 200;
  const w = worker({ network: () => ({ status, body: `s${status}` }) });
  await w.get('a.js');
  status = 503;
  assert.equal((await w.get('a.js')).status, 200);
  assert.equal((await w.get('b.js')).status, 503);
  status = 404;
  assert.equal((await w.get('a.js')).status, 404);
});

test('errors, redirects and opaque responses are never cached', async () => {
  for (const result of [{ status: 404 }, { redirected: true }, { type: 'opaque' }]) {
    const w = worker({ network: () => result });
    await w.get('a.js');
    assert.deepEqual(w.stored(), []);
  }
});

test('requests outside the app, and writes, are left to the browser', async () => {
  const w = worker({ network: () => ({}) });
  assert.equal(await w.get('https://example.test/other/a.js'), undefined);
  assert.equal(await w.get('a.js', { method: 'POST' }), undefined);
  assert.equal(w.fetched.length, 0);
});

test('activation removes only older caches of this app', async () => {
  const names = ['matriks-offline-v0', `matriks-offline-${current}`, 'another-app'];
  const w = worker({ network: () => ({}), names });
  await w.dispatch('activate', {});
  assert.deepEqual([...w.stores.keys()], names.slice(1));
});

test('the page can hand over what it loaded before the worker ran', async () => {
  const w = worker({ network: (url) => (url.endsWith('gone.js') ? offline() : { body: 'x' }) });
  const cacheUrls = [`${scope}main.dart.js`, `${scope}gone.js`, 'https://elsewhere.test/x.js'];
  await w.dispatch('message', { data: { cacheUrls } });
  const stored = w.stored();
  assert.ok(stored.includes(scope) && stored.includes(`${scope}main.dart.js`));
  assert.ok(!stored.some((url) => url.includes('gone') || url.includes('elsewhere')));
  const before = w.fetched.length;
  await w.dispatch('message', { data: { cacheUrls: [`${scope}main.dart.js`] } });
  assert.equal(w.fetched.length, before, 'cached files are not fetched again');
  await w.dispatch('message', { data: 'not a list' });
});
