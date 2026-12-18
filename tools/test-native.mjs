import fs from 'node:fs';
import path from 'node:path';
import vm from 'node:vm';
import assert from 'node:assert/strict';
import { fileURLToPath } from 'node:url';
const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const dir = path.join(root, 'Shared', 'Engine');
const defaults = fs.readFileSync(path.join(dir, 'defaults.json'), 'utf8');
const source = ['engine.js', 'native.js'].map(name => fs.readFileSync(path.join(dir, name), 'utf8')).join('\n;\n');

const suiteSource = fs.readFileSync(path.join(root, 'tools', 'schedule-suite.js'), 'utf8');
const ctx = vm.createContext({});
vm.runInContext(source + '\n' + suiteSource + '\nthis.N = N;', ctx);
let count = 0;
ctx.runDailySuite(ctx.N, defaults, (condition, name) => { assert.ok(condition, name); count++; });
console.log(`V8: ${count}/${count} passed`);
if (process.argv.includes('--webkit')) {
  const { webkit } = await import('playwright');
  const browser = await webkit.launch();
  try {
    const page = await browser.newPage({ timezoneId: 'Europe/Madrid' });
    const count = await page.evaluate(([source, defaults, fn]) => {
      (0,eval)(source + '\n' + fn + '\n;window.N = N;');
      let passed = 0;
      window.runDailySuite(window.N,defaults,(condition,name) => { if (!condition) throw new Error(name); passed++; });
      return passed;
    },[source,defaults,suiteSource]);
    console.log(`JavaScriptCore (WebKit): ${count}/${count} passed`);
  } finally { await browser.close(); }
}
