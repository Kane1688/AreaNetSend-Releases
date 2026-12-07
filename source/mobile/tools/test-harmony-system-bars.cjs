const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');
const { stripTypeScriptTypes } = require('node:module');

const source = fs.readFileSync(path.join(__dirname, '../ohosApp/entry/src/main/ets/kuikly/LocalSendSystemBars.ets'), 'utf8');
const js = stripTypeScriptTypes(source.replace("import window from '@ohos.window';", '')
  .replace('export class LocalSendSystemBars', 'class LocalSendSystemBars'), { mode: 'transform' });
const bars = vm.runInNewContext(js + '\nLocalSendSystemBars');

async function main() {
  const windowCalls = [];
  let releaseFirst;
  const firstCall = new Promise(resolve => { releaseFirst = resolve; });
  const mockWindow = {
    async setWindowSystemBarProperties(properties) {
      windowCalls.push({ ...properties });
      if (windowCalls.length === 1) await firstCall;
    }
  };
  const background = [];
  const listener = color => background.push(color);
  const token = bars.attach(mockWindow);
  bars.observe(listener);
  const light = bars.update(0xFFF5F6F8 | 0, true);
  await Promise.resolve();
  const obsolete = bars.update(0xFF000000 | 0, false);
  const dark = bars.update(0xFF111214 | 0, false);
  releaseFirst();
  assert.equal(await light, false);
  assert.equal(await obsolete, false);
  assert.equal(await dark, true);
  assert.deepEqual(windowCalls, [
    { statusBarColor: '#fff5f6f8', navigationBarColor: '#fff5f6f8', statusBarContentColor: '#FF20232A', navigationBarContentColor: '#FF20232A' },
    { statusBarColor: '#ff111214', navigationBarColor: '#ff111214', statusBarContentColor: '#FFFFFFFF', navigationBarContentColor: '#FFFFFFFF' }
  ]);
  assert.deepEqual(background, ['#fff5f6f8', '#ff000000', '#ff111214']);

  // Closing the page unregisters its callback; a queued update from the old
  // main window must not be applied after a replacement has been attached.
  bars.unobserve(listener);
  const stale = bars.update(0xFFFFFFFF | 0, true);
  bars.detach(token);
  const next = [];
  const nextToken = bars.attach({ async setWindowSystemBarProperties(properties) { next.push({ ...properties }); } });
  bars.reapply(token);
  assert.equal(await stale, false);
  assert.equal(await bars.update(0xFF111214 | 0, false), true);
  assert.equal(windowCalls.length, 2);
  assert.equal(next.length, 1);
  assert.equal(next[0].statusBarColor, '#ff111214');
  assert.equal(background.length, 3);
  bars.detach(nextToken);
  assert.equal(await bars.update(0xFFFFFFFF | 0, true), false);
  console.log('Harmony system bar appearance: OK');
}

main().catch(error => { console.error(error); process.exitCode = 1; });
