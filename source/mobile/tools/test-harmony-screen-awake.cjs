'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const { stripTypeScriptTypes } = require('node:module');

function fixture() {
  const phases = [];
  const source = stripTypeScriptTypes(fs.readFileSync(path.join(__dirname,
    '../ohosApp/entry/src/main/ets/kuikly/LocalSendScreenAwake.ets'), 'utf8')
    .replace(/^import .*;\r?\n/gm, '')).replace(/^export /gm, '');
  const api = new Function('transportTrace', 'nativeErrorCode', source + '\nreturn LocalSendScreenAwake;')(
    (_id, _connection, phase) => phases.push(phase), error => error.code || 0);
  function window(name, previous = false, action = async () => {}) {
    const result = { name, value: previous, calls: [],
      getWindowProperties() { return { isKeepScreenOn: result.value }; },
      async setWindowKeepScreenOn(value) {
        result.calls.push(value);
        await action(value);
        result.value = value;
      } };
    return result;
  }
  return { api, window, phases, flush: () => api.work };
}

function deferred() {
  let resolve;
  const promise = new Promise(done => { resolve = done; });
  return { promise, resolve };
}
const tick = () => new Promise(done => setImmediate(done));

test('idle windows stay unchanged; one active transfer holds and releases the foreground window', async () => {
  const f = fixture(); const w = f.window('main');
  f.api.attach(w, true); await f.flush();
  assert.deepEqual(w.calls, []);
  await f.api.update('transfer-module', true);
  assert.equal(w.value, true);
  await f.api.update('transfer-module', false);
  assert.deepEqual(w.calls, [true, false]);
});

test('background releases without losing transfer ownership and foreground restores it', async () => {
  const f = fixture(); const w = f.window('main');
  const token = f.api.attach(w, true);
  await f.api.update('module', true);
  f.api.foreground(token, false); await f.flush();
  assert.equal(w.value, false);
  await f.api.update('module', true);
  assert.deepEqual(w.calls, [true, false], 'Progress in the background must not relight the screen');
  f.api.foreground(token, true); await f.flush();
  assert.equal(w.value, true);
  await f.api.update('module', false);
  assert.equal(w.value, false);
});

test('old module teardown cannot release a newer module claim', async () => {
  const f = fixture(); const w = f.window('main');
  f.api.attach(w, true);
  await f.api.update('old-module', true);
  await f.api.update('new-module', true);
  await f.api.update('old-module', false);
  assert.deepEqual(w.calls, [true]);
  await f.api.update('new-module', false);
  assert.deepEqual(w.calls, [true, false]);
});

test('a late asynchronous enable is compensated after the last transfer stops', async () => {
  const enable = deferred(); const f = fixture();
  const w = f.window('main', false, value => value ? enable.promise : Promise.resolve());
  f.api.attach(w, true);
  const start = f.api.update('module', true); await tick();
  assert.deepEqual(w.calls, [true]);
  const stop = f.api.update('module', false);
  enable.resolve(); await start; await stop;
  assert.deepEqual(w.calls, [true, false]);
  assert.equal(w.value, false);
});

test('a late enable during window replacement releases the old window before holding the new one', async () => {
  const enable = deferred(); const f = fixture();
  const old = f.window('old', false, value => value ? enable.promise : Promise.resolve());
  const next = f.window('next'); const oldToken = f.api.attach(old, true);
  const start = f.api.update('module', true); await tick();
  const nextToken = f.api.attach(next, true);
  f.api.foreground(oldToken, false); f.api.detach(oldToken);
  enable.resolve(); await start; await f.flush();
  assert.deepEqual(old.calls, [true, false]);
  assert.deepEqual(next.calls, [true]);
  f.api.detach(nextToken); await f.flush();
  assert.equal(next.value, false);
});

test('a pre-existing screen-on value is restored rather than cleared', async () => {
  const f = fixture(); const w = f.window('main', true);
  const token = f.api.attach(w, true);
  await f.api.update('module', true);
  f.api.foreground(token, false); await f.flush();
  assert.equal(w.value, true);
  assert.deepEqual(w.calls, [true, true]);
  await f.api.update('module', false);
  assert.deepEqual(w.calls, [true, true]);
});

test('a destroyed old window does not delay holding its live replacement', async () => {
  const f = fixture();
  const old = f.window('destroyed', false, async value => {
    if (!value) throw Object.assign(new Error('Window has been destroyed'), { code: 1300002 });
  });
  const next = f.window('replacement');
  f.api.attach(old, true);
  await f.api.update('module', true);
  f.api.attach(next, true);
  await f.flush();
  assert.deepEqual(old.calls, [true, false]);
  assert.deepEqual(next.calls, [true], 'The attach transition itself must hold the replacement window');
  assert.equal(next.value, true);
});

test('a failed enable ends its request and can retry on a later update', async () => {
  const f = fixture(); let reject = true;
  const w = f.window('main', false, async value => {
    if (value && reject) throw Object.assign(new Error('OS window unavailable'), { code: 1300003 });
  });
  f.api.attach(w, true); await f.flush();
  await f.api.update('module', true);
  assert.equal(w.value, false);
  assert.ok(f.phases.includes('screenKeepOnEnableFailed'));
  reject = false;
  await f.api.update('module', true);
  assert.equal(w.value, true);
  await f.api.update('module', false);
  assert.equal(w.value, false);
});

test('a transient release failure retries on the next lifecycle transition', async () => {
  const f = fixture(); let reject = true;
  const w = f.window('main', false, async value => {
    if (!value && reject) throw Object.assign(new Error('OS service unavailable'), { code: 1300003 });
  });
  const token = f.api.attach(w, true);
  await f.api.update('module', true);
  await f.api.update('module', false);
  assert.equal(w.value, true);
  reject = false;
  f.api.foreground(token, false); await f.flush();
  assert.equal(w.value, false);
});
