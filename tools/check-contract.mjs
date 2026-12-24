// Перевіряє, що JSON з native.js декодується в Swift-структури з Shared/DailyCore.swift:
// кожне необов'язкове поле Swift є в JSON і має правильний тип. Swift на Windows не зібрати,
// тож цей тест ловить розбіжності моделі до збірки на Mac.
import fs from 'node:fs';
import path from 'node:path';
import vm from 'node:vm';
import { fileURLToPath } from 'node:url';

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const E = path.join(ROOT, 'Shared', 'Engine');
const swift = fs.readFileSync(path.join(ROOT, 'Shared', 'DailyCore.swift'), 'utf8');

// struct Name: Codable ... { var a: T; var b: T? ... }
const structs = {};
for (const h of swift.matchAll(/struct (\w+): Codable[^{]*\{/g)) {
  let i = h.index + h[0].length, depth = 1, j = i;
  while (depth && j < swift.length) { if (swift[j] === '{') depth++; else if (swift[j] === '}') depth--; j++; }
  // Лише поля верхнього рівня: прибираємо тіла обчислюваних властивостей.
  let body = swift.slice(i, j - 1), flat = '', dd = 0;
  for (const ch of body) { if (ch === '{') { dd++; if (dd === 1) flat += '{'; continue; } if (ch === '}') { dd--; continue; } if (dd === 0) flat += ch; }
  const m = [null, h[1], flat];
  const fields = {};
  for (const f of m[2].matchAll(/\bvar (\w+): ([^;\n{=]+?)\s*([;\n{=]|$)/g)) {
    if (f[3] === '{' || f[3] === '=') continue;
    fields[f[1]] = f[2].trim();
  }  structs[m[1]] = fields;
}

const errors = [];
function check(type, v, where) {
  type = type.trim();
  if (type.endsWith('?')) { if (v == null) return; return check(type.slice(0, -1), v, where); }
  if (v === null || v === undefined) return errors.push(`${where}: null для ${type}`);
  if (/^\[[\w]+: [\w\[\]]+\]$/.test(type)) { const vt = type.slice(1, -1).split(': ')[1]; if (typeof v !== 'object' || Array.isArray(v)) return errors.push(`${where}: не словник`); for (const k in v) check(vt, v[k], `${where}.${k}`); return; }
  if (type.startsWith('[')) { if (!Array.isArray(v)) return errors.push(`${where}: не масив (${type})`); v.forEach((x, i) => check(type.slice(1, -1), x, `${where}[${i}]`)); return; }
  if (type === 'String') return typeof v === 'string' || errors.push(`${where}: ${typeof v} замість String`);
  if (type === 'Double') return typeof v === 'number' || errors.push(`${where}: ${typeof v} замість Double`);
  if (type === 'Int') return (typeof v === 'number' && Number.isInteger(v)) || errors.push(`${where}: ${JSON.stringify(v)} замість Int`);
  if (type === 'Bool') return typeof v === 'boolean' || errors.push(`${where}: ${typeof v} замість Bool`);
  const S = structs[type]; if (!S) return errors.push(`${where}: невідомий тип ${type}`);
  if (typeof v !== 'object') return errors.push(`${where}: не об'єкт ${type}`);
  for (const [k, t] of Object.entries(S)) check(t, v[k], `${where}.${k}`);
}

process.env.TZ = process.env.TZ || 'Europe/Madrid';
const ctx = { console }; vm.createContext(ctx);
vm.runInContext(['engine.js', 'native.js'].map(f => fs.readFileSync(path.join(E, f), 'utf8')).join('\n;\n') + ';this.N=N;', ctx);
const N = ctx.N, J = s => JSON.parse(s);
J(N.init(fs.readFileSync(process.env.DAILY_DEF || path.join(E, 'defaults.json'), 'utf8'), null));

const base = new Date(2027, 0, 11, 0, 0).getTime(); // понеділок, навчальний тиждень
for (let d = 0; d < 9; d++) {
  for (let h = 0; h < 24; h += 1) {
    const t = base + d * 864e5 + h * 3600e3 + 17 * 60e3;
    check('VView', J(N.view(t)), `view d${d} h${h}`);
  }
  const key = new Date(base + d * 864e5 + 12 * 3600e3).toISOString().slice(0, 10);
  check('VDay', J(N.day(key, base + d * 864e5 + 9 * 3600e3)), `day ${key}`);
}
for (const v of J(N.timeline(base + 7 * 3600e3, 40))) check('VView', v, 'timeline');
// День із відмітками, вихідний, канікули
N.act(base + 7 * 3600e3, JSON.stringify({ id: 'done', arg: 'wake' }));
check('VDay', J(N.day('2027-01-11', base + 9 * 3600e3)), 'day з відміткою');
check('VDay', J(N.day('2026-12-25', base)), 'day свято');
check('VDay', J(N.day('2027-01-16', base)), 'day субота');
for (const m of J(N.month(2026, 11))) check('VMonthDay', m, 'month ' + m.key);
for (const m of J(N.month(2027, 0))) check('VMonthDay', m, 'month ' + m.key);
check('VStats', J(N.stats('2027-01-01', '2027-01-31', base + 9 * 3600e3)), 'stats');
for (const n of J(N.notifications(base, 5, 55))) check('VNotif', n, 'notif');
check('VCare', J(N.care()), 'care');
for (let w = 0; w < 7; w++) check('VMeals', J(N.meals(w)), 'meals ' + w);
for (const x of J(N.dishes())) check('VDish', x, 'dish ' + x.id);
check('VMealInfo', J(N.mealInfo()), 'mealInfo');
check('VShop', J(N.shop(base)), 'shop');
N.saveEvent(JSON.stringify({ name: 'Тест', date: '2027-01-12', s: '19:00', e: '20:00', rep: 'weekly' }));
for (const x of J(N.events())) check('VEvent', x, 'event');
check('VResult', J(N.toggleItem('2027-01-11', 'wake', 0, base + 7 * 3600e3)), 'toggleItem');
check('VResult', J(N.setPath('app.theme', '"dark"')), 'setPath');

// Період практики, питання дня й редактор дня (вигадані дати лютого).
if (Object.keys(J(N.cfg()).periods || {}).length) {
  for (let d = 0; d < 16; d++) {
    const t = Date.UTC(2027, 1, 1 + d, 11), key = new Date(t).toISOString().slice(0, 10);
    check('VDay', J(N.day(key, t)), 'період ' + key);
    for (const h of [-4, -2, 0, 3, 5, 6, 8]) check('VView', J(N.view(t + h * 3600e3)), 'період view ' + key + ' ' + h);
  }
  const asks = J(N.asks(Date.UTC(2027, 1, 1, 6), 12));
  for (const a of asks) { check('VAsk', a, 'ask ' + a.key); check('VResult', J(N.answer(a.key, a.id, 'skip')), 'answer'); }
  check('VWork?', J(N.work(Date.UTC(2027, 1, 3, 11), '')), 'work');
  for (const m of J(N.month(2027, 1))) check('VMonthDay', m, 'month ' + m.key);
}

// Канікули з шаблоном: режим, підйом і сон, діапазони, імпорт з розбіжністю.
{
  const t = Date.parse('2027-06-14T10:00:00+02:00'), off = J(N.setOff(JSON.stringify({ from: '2027-06-14', to: '2027-06-27', name: 'Тест', kind: 'vacation', tpl: 'rest' }))); check('VResult', off, 'setOff');
  for (let i = 0; i < 16; i++) { const key = new Date(t + i * 864e5).toISOString().slice(0, 10); check('VSleep', J(N.sleep(key)), 'sleep ' + key); check('VDay', J(N.day(key, t)), 'шаблон ' + key); for (let h = 0; h < 24; h += 2) check('VView', J(N.view(t + i * 864e5 + h * 36e5)), 'шаблон view ' + key + ' ' + h); }
  check('VMode', J(N.mode(t)), 'mode'); check('VReset', J(N.resetSleep('2027-06-15', 'range', 'bed', false, t)), 'reset'); check('VHorizon', J(N.horizon(t, 16, 60)), 'horizon'); check('VSig', J(N.sig(t)), 'sig');
  check('VRangePlan?', J(N.rangePlan(t, '2027-06-14')), 'rangePlan'); check('VResult', J(N.setRange(t, '2027-06-14', 'gym', '{"2":["15:00","16:30","Заняття"],"1":null}')), 'setRange'); N.setDay('2027-06-22', 'flag', '{"f":"noSpanish","on":true}'); check('VRangePlan?', J(N.rangePlan(t, '2027-06-14')), 'rangePlan після змін'); check('VResult', J(N.resetRange(t, '2027-06-14', 'gym')), 'resetRange'); if (N.rangePlan(t, '2027-06-20') !== 'null') errors.push('невідомий період має бути null');
  for (const x of J(N.ranges())) check('VRange', x, 'range'); for (const x of J(N.templates())) check('VTemplate', x, 'template'); check('VResult', J(N.copyTemplate('rest', 'Копія')), 'copy');
  N.setPath('week.wake.1', '"07:45"'); const u = J(fs.readFileSync(path.join(E, 'defaults.json'), 'utf8')); u.week.wake['1'] = '07:05'; const im = J(N.prepareImport(JSON.stringify(u), N.pack(), false, '[]')); check('VImportPlan', im, 'import'); if (!im.conflicts.length) errors.push('немає розбіжності імпорту');
}
const used = Object.keys(structs).length;
if (process.argv.includes('--fields')) for (const [k, v] of Object.entries(structs)) console.log(k, Object.keys(v).length, Object.keys(v).join(','));
console.log(JSON.stringify({ structs: used, errors: errors.length, first: errors.slice(0, 15) }));
process.exit(errors.length ? 1 : 0);
