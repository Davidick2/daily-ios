// Вигадані профілі для симулятора. Використання: node tools/visual-fixture.mjs <файл> [vacation|period|plain]
import fs from 'node:fs';
const [out, mode = 'vacation'] = process.argv.slice(2), f = JSON.parse(fs.readFileSync('Shared/Engine/defaults.json', 'utf8'));
delete f._fixture;
if (mode === 'vacation') {
  // Два вигадані тижні канікул. Час знімків задає DAILY_CLOCK, напр. 2027-06-16T11:40.
  f.calendar.off = [{ from: '2027-06-14', to: '2027-06-27', name: 'Літні вихідні', kind: 'vacation' }, { from: '2027-08-02', to: '2027-08-15', name: 'Серпневі канікули', kind: 'vacation' }];
  f.offPlan = { '2027-06-14': { tpl: 'rest' } };
  f.confirm = { '2027-06-17': { name: 'Демо-свято', what: ['spanish'] } };
  Object.assign(f.periods.demo, { from: '2027-06-28', to: '2027-07-09', back: '2027-07-12' });
}
if (mode === 'period') { Object.assign(f.periods.demo, { from: '2027-06-14', to: '2027-06-25', back: '2027-06-28' }); f.confirm = { '2027-06-17': { name: 'Демо-свято', text: 'Уточнити зміну', what: ['work'] } }; }
fs.writeFileSync(out, JSON.stringify(f));
