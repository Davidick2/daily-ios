import fs from 'node:fs';
import path from 'node:path';
import vm from 'node:vm';
import assert from 'node:assert/strict';
import { fileURLToPath } from 'node:url';
const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const dir = path.join(root, 'Shared', 'Engine');
const defaults = fs.readFileSync(path.join(dir, 'defaults.json'), 'utf8');
const source = ['engine.js', 'native.js'].map(name => fs.readFileSync(path.join(dir, name), 'utf8')).join('\n;\n');
const suite = (N, text, expect) => {
  const parse = JSON.parse, date = (key, time) => new Date(key + 'T' + time + ':00').getTime();
  const day = (key, time = '12:00') => parse(N.day(key, date(key, time)));
  expect(parse(N.init(text, null)).ok, 'init');
  for (const key of ['2026-12-14','2026-12-15','2026-12-16','2026-12-17','2026-12-18','2026-12-19','2026-12-20']) {
    const d = day(key);
    expect(d.blocks.length > 5, 'day ' + key);
    expect(d.blocks.every(b => b.eMs >= b.sMs), 'times ' + key);
    expect(d.progress.total > 0, 'progress ' + key);
  }
  expect(!day('2027-01-05').info.college, 'vacation');
  const gymDay = '2026-12-16';
  const view = parse(N.view(date(gymDay, '17:15')));
  expect(view.id === 'gym' && view.actions.some(a => a.id === 'finish'), 'gym widget action');
  expect(view.up.length > 0 && view.nextMs > view.at, 'widget next');
  const timeline = parse(N.timeline(date(gymDay, '05:00'), 90));
  expect(timeline.length > 15 && timeline.every((v,i) => !i || timeline[i-1].at < v.at), 'ordered timeline');
  expect(timeline.some(v => v.key === '2026-12-17'), 'midnight');
  N.act(date(gymDay,'17:20'), '{"id":"finish","arg":"gym"}');
  expect(day(gymDay,'17:21').blocks.find(b => b.id === 'gym')?.st === 'done', 'finish gym');
  const backup = N.pack();
  expect(parse(N.init(text, backup)).ok && day(gymDay,'17:21').blocks.find(b => b.id === 'gym')?.st === 'done', 'persist');
  const stats = parse(N.stats('2026-12-01','2026-12-31',date(gymDay,'17:21')));
  expect(stats.days === 1 && stats.gym.done === 1 && stats.done === 1, 'explicit statistics');
  expect(parse(N.saveEvent('{"name":"Зустріч","date":"2026-12-15","s":"16:00","e":"16:30","rep":"weekly"}')).ok, 'event');
  expect(day('2026-12-22').blocks.some(b => b.title === 'Зустріч'), 'weekly recurrence');
  N.deleteEvent(parse(N.events())[0].id,'2026-12-22');
  expect(!day('2026-12-22').blocks.some(b => b.title === 'Зустріч'), 'recurrence exception');
  expect(parse(N.setPath('spanish.sessions.2.1','"19:30"')).ok, 'edit schedule');
  expect(day('2026-12-15').blocks.some(b => b.id === 'spanish' && b.e === 1170), 'edited time');
  expect(!parse(N.setPath('week.wake','5')).ok, 'reject invalid edit');
  expect(parse(N.resetPath('spanish.sessions.2.1')).ok, 'reset field');
  expect(parse(N.setPath('spanish.sessions.2','null')).ok, 'disable recurring session');
  expect(parse(N.init(text,N.pack())).ok && !day('2026-12-15').blocks.some(b => b.id === 'spanish'), 'disabled session persists');
  const reminders = parse(N.notifications(date(gymDay,'05:00'),5,55));
  expect(reminders.length > 10 && reminders.length <= 55, 'notification limit');
  expect(new Set(reminders.map(n => n.id)).size === reminders.length, 'unique notifications');
  N.setPath('notify.cats.meal','false');
  expect(!parse(N.notifications(date(gymDay,'05:00'),5,55)).some(n => n.cat === 'meal'), 'notification settings');
  expect(parse(N.checkDefaults(text)).ok && parse(N.checkImport(text,N.pack())).ok, 'validate import');
  expect(!parse(N.checkDefaults('{}')).ok && !parse(N.importText('{broken')).ok, 'invalid import');
  const d = parse(text); d.week.wake['3'] = '09:00';
  expect(parse(N.checkImport(JSON.stringify(d),backup)).ok, 'changed baseline preserves marks');
  expect(parse(N.init(JSON.stringify(d),backup)).ok && day(gymDay,'17:21').blocks.find(b => b.id === 'gym')?.st === 'done', 'restore after import');
  expect(new Date(day('2027-03-28').wakeMs).getHours() === 8, 'spring DST');
  expect(new Date(day('2026-10-25').wakeMs).getHours() === 8, 'autumn DST');
};
const ctx = vm.createContext({});
vm.runInContext(source + '\nthis.N = N;', ctx);
let count = 0;
suite(ctx.N, defaults, (condition, name) => { assert.ok(condition, name); count++; });
console.log(`V8: ${count}/${count} passed`);
if (process.argv.includes('--webkit')) {
  const { webkit } = await import('playwright');
  const browser = await webkit.launch();
  try {
    const page = await browser.newPage({ timezoneId: 'Europe/Madrid' });
    const count = await page.evaluate(([source, defaults, fn]) => {
      (0,eval)(source + '\n;window.N = N;');
      let passed = 0;
      (0,eval)('(' + fn + ')')(window.N,defaults,(condition,name) => { if (!condition) throw new Error(name); passed++; });
      return passed;
    },[source,defaults,suite.toString()]);
    console.log(`JavaScriptCore (WebKit): ${count}/${count} passed`);
  } finally { await browser.close(); }
}
