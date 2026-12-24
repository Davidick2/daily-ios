// Вигадані профілі для симулятора. Використання: node tools/visual-fixture.mjs <файл> [vacation|period|plain]
import fs from 'node:fs';
const [out, mode = 'vacation'] = process.argv.slice(2), f = JSON.parse(fs.readFileSync('Shared/Engine/defaults.json', 'utf8'));
delete f._fixture;
if (mode === 'vacation') {
  // Два вигадані тижні канікул. Час знімків задає DAILY_CLOCK, напр. 2027-06-16T11:40.
  f.calendar.off = [{ from: '2027-06-14', to: '2027-06-27', name: 'Літні вихідні', kind: 'vacation' }, { from: '2027-08-02', to: '2027-08-15', name: 'Серпневі канікули', kind: 'vacation' }];
  f.offPlan = { '2027-06-14': { tpl: 'rest' } };
  f.confirm = { '2027-06-17': { name: 'Демо-свято', what: ['spanish'] } };
  // Стільки рецептів, скільки буває у справжньому профілі: список має відкриватися швидко.
  const kinds = ['Суп', 'Паста', 'Салат', 'Омлет', 'Каша', 'Рагу', 'Рис', 'Риба', 'Тост', 'Йогурт'], adds = ['з овочами', 'по-домашньому', 'із зеленню', 'з насінням'];
  for (let i = 1; i <= 117; i++) f.meals.dishes['demo-x' + i] = { name: kinds[i % 10] + ' ' + adds[i % 4] + ' ' + i, ing: [['Демо-продукт ' + i, 50 + i, 'г'], ['Вода', 200, 'мл']], steps: ['Підготуй продукти.', 'Готуй ' + (5 + i % 20) + ' хв на середньому вогні.', 'Подавай.'], portions: 1, minutes: 10 + i % 30, k: [300 + i, 20, 10, 40], how: 'Вигаданий рецепт для перевірок.' };
  Object.assign(f.periods.demo, { from: '2027-06-28', to: '2027-07-09', back: '2027-07-12' });
}
if (mode === 'period') { Object.assign(f.periods.demo, { from: '2027-06-14', to: '2027-06-25', back: '2027-06-28' }); f.confirm = { '2027-06-17': { name: 'Демо-свято', text: 'Уточнити зміну', what: ['work'] } }; }
fs.writeFileSync(out, JSON.stringify(f));
