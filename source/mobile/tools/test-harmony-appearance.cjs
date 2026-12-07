const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');
const { stripTypeScriptTypes } = require('node:module');

const source = fs.readFileSync(path.join(__dirname, '../ohosApp/entry/src/main/ets/kuikly/LocalSendAppearance.ets'), 'utf8');
const js = stripTypeScriptTypes(source.replace("import ConfigurationConstant from '@ohos.app.ability.ConfigurationConstant';", '')
  .replace('export class LocalSendAppearance', 'class LocalSendAppearance'), { mode: 'transform' });
const modes = { COLOR_MODE_DARK: 0, COLOR_MODE_LIGHT: 1, COLOR_MODE_NOT_SET: -1 };
const appearance = vm.runInNewContext(js + '\nLocalSendAppearance', { ConfigurationConstant: { ColorMode: modes } });
const values = [];
const listener = dark => values.push(dark);
assert.equal(appearance.current(), undefined);
appearance.attach(listener);
appearance.update(modes.COLOR_MODE_DARK);
appearance.update(modes.COLOR_MODE_NOT_SET);
appearance.update(undefined);
appearance.update(modes.COLOR_MODE_LIGHT);
assert.deepEqual(values, [true, false]);
assert.equal(appearance.current(), false);
appearance.detach(() => {});
appearance.update(modes.COLOR_MODE_DARK);
appearance.detach(listener);
appearance.update(modes.COLOR_MODE_LIGHT);
assert.deepEqual(values, [true, false, true]);
console.log('Harmony system appearance: OK');
