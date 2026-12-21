// Вигаданий профіль для знімків у симуляторі. З аргументом period зміна «Демо-практики» триває саме зараз.
import fs from 'node:fs';
const [out, mode] = process.argv.slice(2), f = JSON.parse(fs.readFileSync('Shared/Engine/defaults.json', 'utf8'));
delete f._fixture;
if (mode === 'period') {
  const day = n => new Date(Date.now() + n * 864e5).toLocaleDateString('sv', { timeZone: 'Europe/Madrid' });
  const h = +new Date().toLocaleTimeString('en-GB', { timeZone: 'Europe/Madrid', hour: '2-digit' }), hm = x => String(x).padStart(2, '0') + ':00', s = Math.min(16, Math.max(8, h - 1));
  Object.assign(f.periods.demo, { from: day(0), to: day(11), back: day(14), days: [0, 1, 2, 3, 4, 5, 6], start: hm(s), end: hm(s + 4) });
  f.confirm = { [day(1)]: { name: 'Демо-свято', text: 'Уточнити зміну', what: ['work'] } };
}
fs.writeFileSync(out, JSON.stringify(f));
