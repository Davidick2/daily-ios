function runDailySuite(N, text, expect) {
  const parse = JSON.parse, date = (key, time) => Date.parse(key + 'T' + time + ':00+01:00');
  const day = (key, time = '12:00') => parse(N.day(key, date(key, time)));
  expect(parse(N.init(text, null)).ok, 'init');
  for (const key of ['2026-12-14','2026-12-15','2026-12-16','2026-12-17','2026-12-18','2026-12-19','2026-12-20']) {
    const d = day(key);
    expect(d.blocks.length > 5, 'day ' + key);
    expect(d.blocks.every(b => b.eMs >= b.sMs), 'times ' + key);
    expect(d.progress.total > 0, 'progress ' + key);
  }
  expect(!day('2027-01-05').info.college, 'vacation');
  const commute = day('2026-12-15','05:00').out;
  expect(commute && commute.bus.length === 2, 'planned commute');
  N.act(commute.bus[0] + 60000, '{"id":"missed","arg":"out"}');
  expect(day('2026-12-15','05:00').out.leaveMs > commute.leaveMs, 'missed bus replans');
  N.init(text,null);
  N.act(date('2026-12-15','09:00'), '{"id":"late"}');
  expect(day('2026-12-15','09:01').out.leaveMs >= date('2026-12-15','09:00'), 'late wake replans');
  N.init(text,null);
  N.act(date('2026-12-15','05:00'), '{"id":"flag","arg":"noCollege"}');
  expect(!day('2026-12-15').info.college, 'college cancellation');
  N.init(text,null);
  const gymDay = '2026-12-16';
  const view = parse(N.view(date(gymDay, '17:15')));
  expect(view.id === 'gym' && view.actions.some(a => a.id === 'finish'), 'gym widget action');
  expect(view.up.length > 0 && view.nextMs > view.at, 'widget next');
  expect(parse(N.view(date(gymDay,'18:10'))).id === 'gym', 'late gym remains active');
  const onPlan = parse(N.view(date(gymDay, '17:15'))), overdue = parse(N.view(date(gymDay, '18:10')));
  expect(/^\d\d:\d\d$/.test(onPlan.next.at) && onPlan.note === '', 'next step has its time while the plan runs');
  expect(overdue.next.at === '' && overdue.next.t.startsWith('Додому') && overdue.note === 'план минув', 'an overdue plan shows no stale time');
  const timeline = parse(N.timeline(date(gymDay, '05:00'), 90));
  expect(timeline.length > 15 && timeline.every((v,i) => !i || timeline[i-1].at < v.at), 'ordered timeline');
  expect(timeline.some(v => v.key === '2026-12-17'), 'midnight');
  N.act(date(gymDay,'17:20'), '{"id":"finish","arg":"gym"}');
  expect(day(gymDay,'17:21').blocks.find(b => b.id === 'gym')?.st === 'done', 'finish gym');
  const backup = N.pack();
  expect(parse(N.init(text, backup)).ok && day(gymDay,'17:21').blocks.find(b => b.id === 'gym')?.st === 'done', 'persist');
  const stats = parse(N.stats('2026-12-01','2026-12-31',date(gymDay,'17:21')));
  expect(stats.days === 1 && stats.gym.done === 1 && stats.done === 1, 'explicit statistics');
  const colDays = c => c.present + c.absent + c.unknown, oneDay = N.stats(gymDay, gymDay, date(gymDay, '17:21')), threeDays = parse(N.stats('2026-12-01', '2026-12-31', date('2026-12-18', '23:00'))).college;
  const studied = ['2026-12-16', '2026-12-17', '2026-12-18'].filter(k => day(k).info.college).length;
  expect(studied > 1 && colDays(threeDays) === studied && colDays(parse(oneDay).college) === (day(gymDay).info.college ? 1 : 0), 'college days without marks stay in the plan');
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
  expect(parse(N.setPath('week.wake.3','"10:00"')).ok, 'edit sample wake');
  expect(parse(N.setPath('app.theme','"dark"')).ok, 'edit presentation');
  const imported = parse(N.prepareImport(text, N.pack(), true, '[]'));
  expect(imported.ok && parse(N.init(text,imported.packed)).ok, 'first personal baseline migration');
  expect(parse(N.cfg()).week.wake['3'] === '08:00' && parse(N.cfg()).app.theme === 'dark', 'discard sample schedule but preserve preferences');
  expect(day(gymDay,'17:21').blocks.find(b => b.id === 'gym')?.st === 'done', 'preserve state during first import');
  N.setPath('week.wake.3','"10:00"');
  const update = parse(N.prepareImport(text,N.pack(),false,'["week.wake"]'));
  expect(update.ok && parse(N.init(text, update.packed)).ok && parse(N.cfg()).week.wake['3'] === '08:00', 'explicit confirmed baseline update');
  expect(parse(N.day('2026-12-17', date('2026-12-17','20:00'))).progress.done === 0, 'elapsed tasks not complete');
  const legacy = {type:'daily.backup',v:1,cfg:{week:{wake:{3:'10:00'}}},state:{days:{'2026-12-16':{b:{wake:{st:'done',at:480}},flags:{}}},events:[],tasks:[]}};
  expect(parse(N.importLegacy(JSON.stringify(legacy))).ok, 'legacy history merge');
  expect(day(gymDay,'17:21').blocks.find(b=>b.id==='gym')?.st==='done' && day(gymDay,'17:21').blocks.find(b=>b.id==='wake')?.st==='done' && parse(N.cfg()).week.wake['3']==='08:00', 'preserve both histories and current schedule');
  // Період практики: вигадані «Демо-практика» й «Демо-свято».
  expect(parse(N.init(text, null)).ok, 'period init');
  const block = (d, id) => d.blocks.find(b => b.id === id);
  let p = day('2027-02-01', '03:00');
  expect(p.info.work && !p.info.college && block(p,'work').s === 600 && block(p,'work').e === 960, 'period shift');
  expect(!p.blocks.some(b => b.cat === 'college') && !p.out && p.edit.leave === '09:35', 'period hides college and computes leave time');
  expect(!day('2027-02-06').info.work && !day('2027-02-06').info.college, 'period weekend');
  expect(!day('2027-02-13').info.work && day('2027-02-15','03:00').info.college, 'return date restores college');
  p = day('2027-02-04', '03:00');
  expect(block(p,'spanish').pend && p.asks.some(a => a.kind === 'time'), 'overlap is a question');
  const other = JSON.stringify(day('2027-02-11', '03:00'));
  expect(parse(N.answer('2027-02-04','spanish','time','18:00','18:45')).ok && block(day('2027-02-04','03:00'),'spanish').s === 1080, 'move one session');
  expect(JSON.stringify(day('2027-02-11','03:00')) === other, 'other dates unchanged');
  expect(block(day('2027-02-05','03:00'),'work').ask, 'holiday shift needs confirmation');
  const total = parse(N.work(date('2027-02-01','08:00'),''));
  expect(total.planned === 10 && total.planMin === 3600 && total.actMin === 0, 'planned hours');
  expect(parse(N.view(date('2027-02-01','12:00'))).actions[0].id === 'finish', 'finish shift action');
  N.act(date('2027-02-01','16:30'), '{"id":"finish","arg":"work"}');
  expect(block(day('2027-02-01','16:31'),'work-ret').s === 990 && parse(N.work(date('2027-02-01','16:31'),'')).actMin === 390, 'actual hours and dependent return');
  expect(parse(N.init(text,N.pack())).ok && parse(N.work(date('2027-02-02','08:00'),'')).actMin === 390, 'actual hours persist');
  N.setPath('periods.demo.walkTo','35');
  expect(day('2027-02-02','03:00').edit.leave === '09:20', 'walking time moves departure');
  expect(!parse(N.setPath('periods.demo.to','"2027-01-01"')).ok, 'reject invalid period');
  expect(new Date(day('2027-03-28').wakeMs).toISOString() === '2027-03-28T06:00:00.000Z', 'spring DST');
  expect(new Date(day('2026-10-25').wakeMs).toISOString() === '2026-10-25T07:00:00.000Z', 'autumn DST');

  // Шаблон канікул: вигаданий діапазон 14–29 червня 2027 (16 днів), літній час +02:00.
  const S = (key, time) => Date.parse(key + 'T' + time + ':00+02:00'), sday = (key, time = '03:00') => parse(N.day(key, S(key, time))), sview = (key, time) => parse(N.view(S(key, time)));
  const next = (key, n) => new Date(Date.parse(key + 'T12:00:00Z') + n * 864e5).toISOString().slice(0, 10), dow = key => new Date(key + 'T12:00:00Z').getUTCDay();
  const hm = m => String(Math.floor(m / 60) % 24).padStart(2, '0') + ':' + String(m % 60).padStart(2, '0'), span = b => b && hm(b.s) + '–' + hm(b.e);
  const sact = (key, time, a) => N.act(S(key, time), JSON.stringify(a)), from = '2027-06-14', to = '2027-06-29', T0 = S(from, '05:00'), dates = []; for (let k = from; k <= to; k = next(k, 1)) dates.push(k);
  N.init(text, null);
  // Без шаблону: старі профілі живуть за звичайним вихідним графіком, субота й неділя — за тижнем.
  N.setPath('week.wake.off', '"09:00"'); expect(parse(N.setOff(JSON.stringify({ from, to, name: 'Тест', kind: 'vacation' }))).ok, 'plain vacation');
  expect(dates.filter(k => sday(k).edit.wake === '09:00').length === 12 && sday('2027-06-19').edit.wake === '08:00', 'profile without a template keeps its behaviour');
  // З шаблоном: одна година підйому на всіх 16 датах, навіть коли заняття у вихідні загалом вимкнено.
  N.setPath('gym.onOffDays', 'false'); N.setPath('spanish.onOffDays', 'false');
  expect(parse(N.setOff(JSON.stringify({ from, to, name: 'Тест', kind: 'vacation', tpl: 'rest', old: { from, to, name: 'Тест' } }))).ok, 'bind template');
  expect(dates.length === 16 && dates.every(k => sday(k).edit.wake === '09:20'), 'template wake on every date');
  expect(dates.slice(0, -1).every(k => sday(k).edit.bed === '23:30') && sday(to).edit.bed === '22:30', 'template bedtime, last evening before lessons is ordinary');
  expect(dates.every(k => !!sday(k).blocks.find(b => b.id === 'gym') === [1, 3, 5].includes(dow(k)) && !!sday(k).blocks.find(b => b.id === 'spanish') === [2, 4].includes(dow(k))), 'template sessions only');
  expect(dates.every(k => { const x = sday(k); return !x.info.college && !x.out && !x.ret && x.info.tpl === 'Вільні дні'; }), 'no college or commute');
  expect(sday('2027-06-13').edit.wake === '08:00' && sday('2027-06-30').info.college && !sday('2027-06-30').info.tpl, 'range boundaries');
  // Повна сітка дня: без накладань, дублів ID, порожніх блоків і розриву між поточною справою та наступною.
  // Кінець залу за планом не є відміткою: доки не натиснуто «Закінчив», активним лишається тренування.
  expect(sview('2027-06-14', '12:40').id === 'gym' && sday('2027-06-14', '12:40').blocks.find(b => b.id === 'gym').st === 'now', 'planned end is not a mark');
  for (const k of dates) {
    if ([1, 3, 5].includes(dow(k))) sact(k, '12:30', { id: 'finish', arg: 'gym' });
    const x = sday(k), main = x.blocks.filter(b => !b.over && !b.pend).sort((a, b) => a.s - b.s);
    expect(main.every((b, i) => b.e > b.s && (i ? b.s === main[i - 1].e : b.s === 0)) && main[main.length - 1].e === 1440, 'continuous day ' + k);
    expect(new Set(x.blocks.map(b => b.id)).size === x.blocks.length, 'unique ids ' + k);
    expect(x.blocks.every(b => { const at = m => parse(N.view(b.sMs + m * 60000)); const v = at(0), last = parse(N.view(b.eMs - 60000)); return b.id === 'mealprep' || (v.id === b.id && last.id === b.id && last.curEndMs === b.eMs && v.untilMs > v.at); }), 'every event is active from its first to its last minute ' + k);
  }
  N.init(N.defaults(), JSON.stringify(Object.assign(parse(N.pack()), { state: {} })));
  // Прогноз на завтра збігається з фактичним завтрашнім днем.
  expect(dates.every(k => JSON.stringify(parse(N.day(next(k, 1), S(k, '22:00'))).blocks.map(b => [b.id, b.s, b.e])) === JSON.stringify(sday(next(k, 1), '00:00').blocks.map(b => [b.id, b.s, b.e]))), 'forecast equals tomorrow');
  expect(dates.every(k => parse(N.sleep(k)).nextWake === sday(next(k, 1)).edit.wake), 'sleep screen forecast');
  // Ланцюжок після залу.
  let q = sday('2027-06-14'); expect(span(q.blocks.find(b => b.id === 'st-lunch')) === '12:40–13:00' && span(q.blocks.find(b => b.id === 'meal-m2')) === '13:00–13:30', 'after gym chain');
  sact('2027-06-14', '12:50', { id: 'finish', arg: 'gym' }); q = sday('2027-06-14', '12:51'); const late = JSON.stringify(q.blocks.map(b => [b.id, b.s]));
  expect(span(q.blocks.find(b => b.id === 'gym-home')) === '12:50–12:55' && span(q.blocks.find(b => b.id === 'st-lunch')) === '13:00–13:20' && q.blocks.find(b => b.id === 'meal-m2').s === 800, 'late finish moves the chain');
  sact('2027-06-14', '12:52', { id: 'finish', arg: 'gym' }); expect(JSON.stringify(sday('2027-06-14', '12:53').blocks.map(b => [b.id, b.s])) === late, 'double tap keeps one finish');
  const packed = N.pack(), cfg = N.defaults(); N.init(cfg, packed); expect(JSON.stringify(sday('2027-06-14', '12:53').blocks.map(b => [b.id, b.s])) === late, 'finish survives restart');
  sact('2027-06-14', '12:54', { id: 'undo' }); expect(sday('2027-06-14', '11:30').blocks.find(b => b.id === 'gym').st === 'now', 'undo finish');
  // Відмітка раніше за план, відкладання й пропуск рухають решту кроків після залу.
  const G1 = '2027-06-14', at1 = id => span(q.blocks.find(b => b.id === id)), step1 = (t, o) => { sact(G1, t, o); q = sday(G1, t); };
  step1('12:50', { id: 'finish', arg: 'gym' }); step1('12:50', { id: 'done', arg: 'gym-home' }); step1('12:50', { id: 'done', arg: 'shower' });
  expect(at1('st-lunch') === '12:50–13:10' && at1('meal-m2') === '13:10–13:40' && sview(G1, '12:50').id === 'st-lunch', 'early marks pull cooking and lunch');
  step1('12:55', { id: 'snooze', arg: 'st-lunch', n: 10 }); expect(at1('st-lunch') === '13:05–13:25' && at1('meal-m2') === '13:25–13:55' && sview(G1, '12:55').id !== 'st-lunch', 'snooze moves the step and lunch');
  step1('13:06', { id: 'snooze', arg: 'st-lunch', n: 10 }); expect(at1('st-lunch') === '13:16–13:36' && at1('meal-m2') === '13:36–14:06', 'second snooze counts from now');
  step1('13:20', { id: 'skip', arg: 'st-lunch' }); expect(at1('meal-m2') === '13:20–13:50' && sview(G1, '13:20').id === 'meal-m2', 'skipped step frees its time');
  step1('13:21', { id: 'move', arg: 'meal-m2', to: 850 }); expect(at1('meal-m2') === '14:10–14:40', 'moved step stands at the chosen time');
  // Відкладання діє і тоді, коли справу вже посунула попередня, а вечірні кроки не лягають поверх їжі чи сну.
  sact(G1, '13:22', { id: 'clear' }); q = sday(G1, '08:00'); const lane = x => x.blocks.filter(b => !b.over && !b.pend && !['done', 'skipped', 'cancelled'].includes(b.st) && b.id !== 'sleep').sort((a, b) => a.s - b.s), calm = x => lane(x).every((b, i, l) => !i || b.s >= l[i - 1].e);
  for (const id of q.blocks.filter(b => ['am', 'pm'].includes(b.group)).map(b => b.id)) {
    const b0 = sday(G1, '08:00').blocks.find(b => b.id === id), t0 = hm(b0.s + 1), again = hm(b0.s + 12);
    sact(G1, t0, { id: 'snooze', arg: id, n: 10 }); const one = sday(G1, t0), v1 = sview(G1, t0).id; sact(G1, again, { id: 'snooze', arg: id, n: 10 }); const two = sday(G1, again), v2 = sview(G1, again).id;
    const s1 = one.blocks.find(b => b.id === id).s, s2 = two.blocks.find(b => b.id === id).s;
    expect(v1 !== id && v2 !== id && s1 >= b0.s + 11 && s2 >= b0.s + 22 && calm(one) && calm(two) && two.blocks.find(b => b.id === 'sleep').s >= Math.min(1410, s2), 'snooze twice ' + id); sact(G1, again, { id: 'clear' });
  }
  N.setPath('notes.' + G1, '{"gym":"Клуб зачиняється раніше"}'); const told = t => sday(G1, t).warn.includes('Клуб зачиняється раніше'); const before1 = told('11:00'); sact(G1, '12:30', { id: 'finish', arg: 'gym' });
  expect(before1 && !told('12:31'), 'club note disappears after the training'); sact(G1, '12:32', { id: 'clear' }); N.setPath('notes.' + G1, 'null');
  const late1 = sday(G1, '08:00').blocks.filter(b => b.cat === 'meal').pop(); sact(G1, '20:30', { id: 'move', arg: late1.id, to: 1390 }); q = sday(G1, '20:30');
  expect(calm(q) && q.blocks.find(b => b.id === late1.id).s === 1390 && q.blocks.find(b => b.id === 'sleep').s === 1410, 'evening steps leave room for a late meal'); sact(G1, '20:31', { id: 'clear' });
  // Непідтверджене заняття: без сигналу про початок, без впливу на статистику, скасування лише цього дня.
  N.setPath('confirm.2027-06-17', '{"name":"Свято","what":["spanish"]}'); q = sday('2027-06-17'); const sp = q.blocks.find(b => b.id === 'spanish');
  expect(sp.ask && !sp.counted && sview('2027-06-17', '16:10').actions.map(a => a.id).join() === 'confirm,decline', 'unconfirmed lesson');
  const starts = () => parse(N.notifications(S('2027-06-16', '20:00'), 2, 60)).filter(n => n.id === 'daily.2027-06-17.spanish').length; expect(starts() === 0, 'no start alert before confirmation');
  const mon = parse(N.month(2027, 5)).find(x => x.key === '2027-06-17'); expect(mon.ask && !mon.changed, 'calendar shows the question');
  N.answer('2027-06-17', 'spanish', 'ok'); expect(starts() === 1 && !parse(N.month(2027, 5)).find(x => x.key === '2027-06-17').ask, 'confirmed lesson alerts');
  N.answer('2027-06-17', 'spanish', 'skip'); q = sday('2027-06-17'); expect(!q.blocks.some(b => ['spanish', 'sp-prep', 'st-words'].includes(b.id)) && sday('2027-06-15').blocks.some(b => b.id === 'spanish') && starts() === 0, 'cancel removes lesson and its preparation for one day');
  // Година сну не рухається, кроки вечора діляться без порожніх інтервалів.
  for (const lead of [15, 30, 45, 60, 120]) { expect(parse(N.setSleep('2027-06-16', 'range', 'lead', String(lead), T0)).ok, 'lead ' + lead); q = sday('2027-06-16'); const pm = q.blocks.filter(b => b.group === 'pm'); expect(pm.length === 4 && pm[0].s === 1410 - lead && pm[3].e === 1410 && pm.every((b, i) => b.e > b.s && (!i || b.s === pm[i - 1].e)) && q.blocks.find(b => b.id === 'sleep').s === 1410, 'evening of ' + lead + ' minutes'); }
  N.resetSleep('2027-06-16', 'range', 'lead', true, T0);
  // Області змін: дата, цей період, звичайний тиждень. Скидання однієї години не стирає решти.
  expect(parse(N.setSleep('2027-06-19', 'date', 'wake', '"10:00"')).ok && sday('2027-06-19').edit.wake === '10:00' && sday('2027-06-20').edit.wake === '09:20', 'one date');
  expect(parse(N.setSleep('2027-06-16', 'range', 'bed', '"00:00"', T0)).ok && parse(N.sleep('2027-06-16')).sleepMin === 560 && sday('2027-06-16').blocks.every(b => b.e > b.s), 'midnight bedtime');
  expect(parse(N.setSleep('2027-06-16', 'range', 'bed', '"00:30"', T0)).ok && parse(N.sleep('2027-06-16')).sleepMin === 530 && sday('2027-06-17').blocks[0].cat === 'free', 'bedtime after midnight');
  expect(parse(N.setSleep('2027-06-16', 'range', 'bed', '"23:59"', T0)).ok && sday('2027-06-16').blocks.find(b => b.id === 'sleep').s === 1439, '23:59 bedtime');
  expect(!parse(N.setSleep('2027-06-16', 'range', 'bed', '"12:00"', T0)).ok && !parse(N.setSleep('2027-06-16', 'range', 'wake', '"23:59"', T0)).ok, 'impossible hours are rejected');
  expect(parse(N.setSleep('2027-06-16', 'week', 'wake', '"07:15"')).ok && sday('2027-06-16').edit.wake === '09:20' && sday('2027-07-07').edit.wake !== sday('2027-07-08').edit.wake, 'ordinary week stays separate');
  let pre = parse(N.resetSleep('2027-06-16', 'range', 'bed', false, T0)); expect(pre.any && pre.from === '23:59' && pre.to === '23:30' && sday('2027-06-16').edit.bed === '23:59', 'reset preview changes nothing');
  N.resetSleep('2027-06-16', 'range', 'bed', true, T0); expect(sday('2027-06-16').edit.bed === '23:30' && parse(N.cfg()).week.wake['3'] === '07:15' && sday('2027-06-19').edit.wake === '10:00', 'reset of one hour keeps the rest');
  expect(parse(N.sleep('2027-06-16')).wake === '09:20' && !parse(N.sleep('2027-06-16')).remind, 'planned wake without a reminder');
  for (const bad of ['5', '{"1":"7 ранку"}']) expect(!parse(N.setPath('week.wake', bad)).ok, 'broken ordinary week is rejected');
  // Перенесення й скасування однієї справи на майбутню дату.
  N.setDay('2027-06-22', 'at', '{"id":"meal-m3","t":"20:30"}'); N.setDay('2027-06-22', 'cancel', '{"id":"st-plan","on":true}'); q = sday('2027-06-22'); expect(q.blocks.find(b => b.id === 'meal-m3').s === 1230 && q.blocks.find(b => b.id === 'st-plan').st === 'cancelled' && sday('2027-06-23').blocks.find(b => b.id === 'meal-m3').s === 1200, 'future date edit');
  N.setDay('2027-06-22', 'plan', 'null'); expect(sday('2027-06-22').blocks.find(b => b.id === 'meal-m3').s === 1200, 'restore day plan');
  // Режим і найближча зміна.
  let mo = parse(N.mode(S('2027-06-20', '12:00'))); expect(mo.kind === 'vacation' && mo.nextKey === '2027-06-30' && mo.nextKind === 'college', 'mode and next change');
  // Другий діапазон із тим самим шаблоном не успадковує разових змін; перетин відхиляється.
  expect(parse(N.setOff('{"from":"2027-08-02","to":"2027-08-08","name":"Інші","kind":"vacation","tpl":"rest"}')).ok && sday('2027-08-07').edit.wake === '09:20' && sday('2027-08-05').blocks.some(b => b.id === 'spanish'), 'reused template');
  expect(!parse(N.setOff('{"from":"2027-08-05","to":"2027-08-12","name":"Перетин","kind":"vacation"}')).ok && !parse(N.setOff('{"from":"2027-08-12","to":"2027-08-10","name":"Навпаки"}')).ok, 'overlapping or reversed ranges are rejected');
  N.setSleep('2027-06-16', 'range', 'wake', '"08:40"', T0); expect(sday('2027-08-04').edit.wake === '09:20' && sday('2027-06-21').edit.wake === '08:40', 'change of one range stays in it');
  // Свято всередині канікул зберігає режим.
  N.setOff('{"from":"2027-08-04","to":"2027-08-04","name":"Свято","kind":"holiday"}'); expect(sday('2027-08-04').info.tpl === 'Вільні дні' && sday('2027-08-04').blocks.some(b => b.id === 'gym'), 'holiday inside a vacation');
  // Години всього періоду. Понеділки: 14, 21 і 28 червня. Минулий день не переписується, сьогоднішній змінюється, лише доки справа не почалася.
  N.init(text, null); N.setOff(JSON.stringify({ from, to, name: 'Тест', kind: 'vacation', tpl: 'rest' }));
  const plain = N.pack(), R = (t, what, v) => parse(N.setRange(t, from, what, JSON.stringify(v))), rp = (t = T0) => parse(N.rangePlan(t, from)), sat = (k, id) => span(sday(k).blocks.find(b => b.id === id)) || '', raw = () => parse(N.cfg()).offPlan[from], M1 = '2027-06-14', M2 = '2027-06-21', M3 = '2027-06-28', noon = S(M2, '13:00');
  let rr = R(noon, 'gym', { 1: ['15:00', '16:30', 'Заняття'] });
  expect(rr.ok && rr.msg.startsWith('Діє з 22 червня') && [M1, M2, M3].map(k => sat(k, 'gym')).join() === '11:00–12:30,11:00–12:30,15:00–16:30', 'a change of the period keeps past days and the started one');
  expect(raw().was.length === 1 && raw().was[0].to === M2 && rp(noon).gym.find(x => x.dow === 1).changed && !rp(noon).gym.find(x => x.dow === 3).changed, 'the period remembers the earlier hours');
  const kept1 = N.pack(), days1 = dates.map(k => N.day(k, noon)); N.init(N.defaults(), kept1); expect(dates.every((k, i) => N.day(k, noon) === days1[i]) && N.pack() === kept1, 'hours of the period survive a restart');
  expect(parse(N.resetRange(noon, from, 'gym')).ok && N.pack() === plain, 'reset of the period leaves no trace');
  rr = R(S(M2, '08:00'), 'gym', { 1: ['12:00', '13:30', 'Заняття'] }); expect(rr.ok && !rr.msg && [M1, M2].map(k => sat(k, 'gym')).join() === '11:00–12:30,12:00–13:30', 'today follows until it starts');
  expect(sat(M2, 'st-lunch') === '13:40–14:00' && sat(M2, 'meal-m2') === '14:00–14:30' && sat(M2, 'gym-home') === '13:30–13:35', 'the chain after the gym moves with it');
  const calm2 = k => { const L = sday(k).blocks.filter(b => !b.over && !b.pend).sort((a, b) => a.s - b.s); return L.every((b, i) => !i || b.s >= L[i - 1].e) && new Set(L.map(b => b.id)).size === L.length; };
  for (const [a, b] of [['10:00', '11:30'], ['14:00', '15:30'], ['16:00', '17:30'], ['18:30', '20:00'], ['19:30', '21:00'], ['20:30', '22:00']]) {
    N.init(N.defaults(), plain); rr = R(T0, 'gym', { 1: [a, b, 'Заняття'], 2: [a, b, 'Заняття'] }); const x = sday(M2), g = x.blocks.find(q => q.id === 'gym'), h = x.blocks.find(q => q.id === 'gym-home'), w = x.blocks.find(q => q.id === 'shower');
    expect(rr.ok && calm2(M2) && (a === '16:00' || calm2('2027-06-22')) && h.s === g.e && w.s === h.e && !x.blocks.some(q => !q.gap && !q.over && !q.pend && q.s >= g.s && q.s < w.s && !['gym', 'gym-home'].includes(q.id)), 'gym at ' + a + ' keeps the way home and the shower together');
  }
  for (const a of ['08:00', '09:30']) { N.init(N.defaults(), plain); R(T0, 'gym', { 1: [a, '10:30', 'Заняття'] }); expect(sday(M2).warn.some(x => /зарано/.test(x)) && !sday('2027-06-23').warn.length, 'gym during the morning routine is reported ' + a); }
  // Пізній підйом: справа, що не вмістилася до залу, не стає між залом і дорогою додому.
  N.init(N.defaults(), plain); sact(M1, '10:05', { id: 'awake' }); { const L = sday(M1, '10:10').blocks, g = L.find(q => q.id === 'gym'), h = L.find(q => q.id === 'gym-home'), l = L.find(q => q.id === 'meal-m2'), p = L.find(q => q.id === 'st-plan'); expect(h.s === g.e && hm(l.s) === '13:00' && p.s >= l.e, 'late wake keeps the chain after the gym'); }
  N.init(N.defaults(), plain); R(T0, 'gym', { 1: null, 2: ['11:00', '12:30', 'Заняття А'] }); R(T0, 'spanish', { 5: ['18:00', '19:00'] }); let z = rp();
  expect(!sat(M2, 'gym') && !sat(M2, 'gym-home') && sat('2027-06-22', 'gym') === '11:00–12:30' && sat('2027-06-18', 'spanish') === '18:00–19:00' && sat('2027-06-18', 'st-words') !== '', 'days of the week can be switched, the preparation follows');
  expect(z.gym.filter(x => x.on).map(x => x.dow).join() === '2,3,5' && z.gym.filter(x => x.changed).map(x => x.dow).join() === '1,2' && z.gym[0].s === '11:00' && !z.warn.length, 'editor shows what is changed');
  R(T0, 'spanish', { 2: ['11:30', '12:30'] }); z = rp(); expect(z.warn.length === 1 && z.warn[0].startsWith('Вівторок') && sday('2027-06-22').warn.some(x => /перетинається/.test(x)), 'overlap inside the period is reported');
  // Закупи й заготовки: справа впритул до них переходить разом із ними й зникає, коли їх вимкнено.
  N.init(N.defaults(), plain); N.setPath('templates.rest.steps', JSON.stringify(parse(N.cfg()).templates.rest.steps.concat([{ id: 'stow', t: 'Розкласти покупки', s: '18:00', e: '18:20', days: [6] }])));
  expect(sat('2027-06-19', 'shopping') === '17:00–18:00' && sat('2027-06-19', 'st-stow') === '18:00–18:20', 'chores of the template');
  expect(R(T0, 'shopping', { day: 5, start: '19:00', end: '20:00' }).ok && sat('2027-06-18', 'shopping') === '19:00–20:00' && sat('2027-06-18', 'st-stow') === '20:00–20:20' && !sat('2027-06-19', 'shopping') && !sat('2027-06-19', 'st-stow') && sat('2027-07-02', 'shopping') === '17:00–18:00', 'shopping moves with its step only inside the period');
  expect(R(T0, 'shopping', { day: -1 }).ok && R(T0, 'mealprep', { day: -1 }).ok && !dates.some(k => ['shopping', 'mealprep', 'st-stow'].some(id => sat(k, id))) && rp().chores.every(x => !x.on && x.changed), 'chores can be switched off for the period');
  expect(parse(N.resetRange(T0, from, 'mealprep')).ok && sat('2027-06-20', 'mealprep') !== '' && !sat('2027-06-19', 'shopping') && parse(N.resetRange(T0, from, 'shopping')).ok && raw().set === undefined, 'each chore returns on its own');
  // Підйом для всього періоду ввечері: сьогоднішній ранок уже минув.
  N.init(N.defaults(), plain); rr = parse(N.setSleep(M2, 'range', 'wake', '"08:50"', S(M2, '21:00'))); z = parse(N.sleep(M2));
  expect(rr.ok && rr.msg !== '' && z.wake === '09:20' && z.rangeWake === '08:50' && z.nextWake === '08:50' && sday(M1).edit.wake === '09:20', 'wake of the period starts tomorrow');
  let back = parse(N.resetSleep(M2, 'range', 'wake', false, S(M2, '21:00'))); expect(back.any && back.from === '08:50' && back.to === '09:20' && parse(N.sleep('2027-06-22')).wake === '08:50', 'preview shows the first day that really changes');
  expect(parse(N.resetSleep(M2, 'range', 'wake', true, S(M2, '21:00'))).ok && N.pack() === plain, 'reset of the wake leaves no trace');
  // Фактичний підйом: окрема відмітка дня, яку можна виправити або прибрати. План від неї не змінюється.
  { const wk = (v, k = M2) => parse(N.setDay(k, 'woke', JSON.stringify(v))), f = () => { const q1 = parse(N.sleep(M2)); return [q1.wake, q1.woke, sday(M2).blocks.find(b => b.id === 'wake').s].join(); }; expect(f() === '09:20,,560' && wk('10:00').ok && f() === '09:20,10:00,600' && !wk('16:00').ok && !wk('25:00').ok && f() === '09:20,10:00,600' && wk(null).ok && f() === '09:20,,560', 'actual wake time can be corrected'); }
  // Окремо змінена дата важливіша за період, інші дати періоду змінюються.
  N.setDay('2027-06-22', 'flag', '{"f":"noSpanish","on":true}'); R(T0, 'spanish', { 2: ['17:00', '18:00'] }); expect(!sat('2027-06-22', 'spanish') && sat('2027-06-15', 'spanish') === '17:00–18:00' && rp().own.some(x => x.key === '2027-06-22' && x.what === 'spanish'), 'a changed date stays above the period');
  // Відмови: минулий чи невідомий період, хибний час, справа без інших днів до кінця періоду.
  const no = (t, what, v, f = from) => { const p0 = N.pack(), x = parse(N.setRange(t, f, what, JSON.stringify(v))); return !x.ok && !!x.err && N.pack() === p0; };
  expect(no(S('2027-07-03', '10:00'), 'gym', { 1: null }) && no(T0, 'gym', { 1: null }, '2027-06-15') && no(T0, 'gym', { 1: ['13:00', '12:00'] }) && no(T0, 'gym', { 1: ['7', '12:00'] }) && no(T0, 'gym', { 8: null }) && no(T0, 'other', {}) && no(T0, 'shopping', { day: 9, start: '10:00', end: '11:00' }) && no(S(M3, '13:00'), 'gym', { 1: ['15:00', '16:00', 'Заняття'] }), 'impossible changes of the period are rejected');
  // Нові дати того самого періоду зберігають його години, інші канікули їх не успадковують.
  N.init(N.defaults(), plain); R(noon, 'gym', { 1: ['15:00', '16:30', 'Заняття'] }); const w0 = JSON.stringify(raw()); expect(parse(N.setOff(JSON.stringify({ from, to: '2027-07-06', name: 'Тест', kind: 'vacation', tpl: 'rest', old: { from, to, name: 'Тест' } }))).ok && JSON.stringify(raw()) === w0 && sat('2027-07-05', 'gym') === '15:00–16:30' && sat(M1, 'gym') === '11:00–12:30', 'longer period keeps its hours');
  N.setOff('{"from":"2027-08-02","to":"2027-08-08","name":"Інші","kind":"vacation","tpl":"rest"}'); expect(sat('2027-08-02', 'gym') === '11:00–12:30' && parse(N.rangePlan(T0, '2027-08-02')).gym.every(x => !x.changed), 'other vacation keeps the template');
  N.setOff('{"from":"2027-09-01","to":"2027-09-02","name":"Коротка","kind":"vacation","tpl":"rest"}'); expect(parse(N.rangePlan(T0, '2027-09-01')).gym.map(x => x.dow).join() === '3,4' && N.rangePlan(T0, '2027-09-05') === 'null', 'short period shows only its own days of the week');
  // Нагадування про підйом: три різні причини мовчання, плановий підйом від них не залежить.
  const rem = () => { const x = parse(N.sleep(M2)); return [x.remind, x.remindOff, x.offAlarm, x.wake].join(); }; expect(rem() === 'false,off,true,09:20', 'no reminder on days off by default'); N.setPath('alarms.offDayAlarm', 'true'); expect(rem() === 'true,,true,09:20' && parse(N.notifications(S(M2, '05:00'), 1, 60)).some(n => n.cat === 'wake'), 'reminder can be switched on');
  N.setPath('notify.cats.wake', 'false'); expect(rem() === 'false,cat,true,09:20', 'switched off kind'); N.setPath('notify.on', 'false'); expect(rem() === 'false,all,true,09:20', 'notifications off');
  // Звичайний тиждень на екрані сну: власні години, а не години шаблону; будній вихідний має окрему годину.
  N.init(N.defaults(), plain); { const wk = parse(N.cfg()).week; z = parse(N.sleep(M2)); expect(z.weekWake === wk.wake['1'] && z.weekBed === wk.bed['1'] && z.wake === '09:20' && z.weekday === 'Кожен понеділок', 'ordinary week is shown next to the template');
    N.setOff('{"from":"2027-07-07","to":"2027-07-07","name":"Свято","kind":"holiday"}'); N.setSleep('2027-07-07', 'week', 'wake', '"08:10"'); z = parse(N.sleep('2027-07-07')); expect(z.weekWake === '08:10' && z.wake === '08:10' && z.weekday === 'Кожен вихідний серед тижня' && parse(N.cfg()).week.wake['3'] === wk.wake['3'], 'a single holiday uses the hour of days off');
    back = parse(N.resetSleep('2027-07-07', 'week', 'wake', false)); expect(back.any && back.from === '08:10' && back.to === wk.wake.off, 'preview of the ordinary week');
    N.setSleep(M2, 'week', 'wake', '"07:05"'); back = parse(N.resetSleep(M2, 'week', 'wake', false)); expect(back.from === '07:05' && back.to === wk.wake['1'] && parse(N.sleep(M2)).wake === '09:20', 'preview shows the week, not the template'); }
  // Скорочена рутина: вибір для дати важливіший за тиждень і не лишає зайвого запису.
  N.init(N.defaults(), plain); { const sh = k => parse(N.sleep(k)).short, q2 = '2027-06-22'; N.setSleep(M2, 'week', 'shortEve', 'true'); expect(sh(M2) && sh(q2), 'short evening for every day'); N.setSleep(M2, 'date', 'shortEve', 'false'); expect(!sh(M2) && sh(q2) && sday(M2).blocks.some(b => b.id === 'face-pm') && !sday(q2).blocks.some(b => b.id === 'face-pm'), 'full evening for one date'); N.setSleep(M2, 'date', 'shortEve', 'true'); expect(sh(M2) && !sday(M2).edit.changed.includes('shortEve'), 'the same choice as in the week is not stored'); }
  // Закрите питання можна прибрати зі списку.
  N.init(N.defaults(), plain); N.setPath('unconfirmed', '["А","Б"]'); expect(parse(N.setPath('unconfirmed', '["Б"]')).ok && parse(N.unconfirmed()).join() === 'Б', 'settled question leaves the list');
  // Імпорт шаблону поверх ручного запису на дату.
  N.init(text, null); N.setDay('2027-06-16', 'over', '{"gym":["18:00","19:00"]}'); const upd = parse(text); upd.calendar.off.push({ from, to, name: 'Тест', kind: 'vacation' }); upd.offPlan = { [from]: { tpl: 'rest' } }; N.setPath('week.wake.1', '"07:45"'); upd.week.wake['1'] = '07:00';
  const imp = parse(N.prepareImport(JSON.stringify(upd), N.pack(), false, '[]')); expect(imp.ok && imp.conflicts.length === 1 && imp.conflicts[0].path === 'week.wake.1' && imp.conflicts[0].mine === '07:45' && imp.conflicts[0].plan === '07:00', 'import reports a conflict');
  N.init(JSON.stringify(upd), imp.packed); q = sday('2027-06-16'); expect(q.edit.diffs.length === 1 && q.blocks.find(b => b.id === 'gym').s === 1080 && parse(N.cfg()).week.wake['1'] === '07:45', 'manual record wins until settled');
  N.settle('2027-06-16', 'gym', false); expect(sday('2027-06-16').blocks.find(b => b.id === 'gym').s === 660 && !sday('2027-06-16').edit.diffs.length, 'plan accepted');
  const twice = N.pack(), again = parse(N.prepareImport(JSON.stringify(upd), twice, false, '[]')); N.init(JSON.stringify(upd), again.packed); expect(N.pack() === twice, 'second import changes nothing');
  // Імпорт поверх власних годин періоду: вони лишаються, решта оновлюється, розбіжність має зрозумілу назву.
  { const t0 = S('2027-06-16', '05:00'), ask = (c, p) => parse(N.prepareImport(JSON.stringify(c), p, false, '[]')), gymOn = w => parse(N.rangePlan(t0, from)).gym.find(x => x.dow === w); N.init(JSON.stringify(upd), again.packed); N.setRange(t0, from, 'gym', '{"1":["15:00","16:30","Своє"]}'); const mine = N.pack(), quiet = ask(upd, mine).conflicts.length, next = parse(JSON.stringify(upd)); next.templates.rest.gym['3'][0] = '10:30'; const im = ask(next, mine); N.init(JSON.stringify(next), im.packed);
    expect(im.ok && im.conflicts.length === quiet && gymOn(1).s === '15:00' && gymOn(3).s === '10:30', 'import keeps own hours of the period');
    next.offPlan[from].set = { gym: { 1: ['17:00', '18:30', 'З файлу'] } }; const x = ask(next, mine), hit = x.conflicts.find(y => y.path.startsWith('offPlan.')); N.init(JSON.stringify(next), x.packed); const kept = gymOn(1).s; N.resetPath(hit.path); expect(hit.title === 'Канікули · тренування, понеділок' && kept === '15:00' && gymOn(1).s === '17:00', 'own hours win until the file is chosen');
    N.init(JSON.stringify(upd), again.packed); N.setRange(t0, from, 'shopping', '{"day":-1}'); next.offPlan[from].set = { chores: { shopping: { day: 5 } } }; const z = ask(next, N.pack()).conflicts.find(y => y.path.startsWith('offPlan.')); expect(z.title === 'Канікули · закупи' && z.mine === 'немає' && z.plan === "п'ятниця", 'days are named in the conflict'); N.init(JSON.stringify(upd), again.packed); }
  // Горизонт сповіщень: важливе не витісняється їжею.
  const many = parse(N.notifications(S('2027-06-14', '05:00'), 16, 60)), key = many.filter(n => ['gym', 'spanish', 'leave'].includes(n.cat)); expect(many.length <= 60 && key.some(n => n.at > S('2027-06-28', '00:00')) && new Set(many.map(n => n.id)).size === many.length, 'important alerts reach the end of the range');
  const hz = parse(N.horizon(S('2027-06-14', '05:00'), 16, 60)); expect(hz.count === many.length && hz.total > hz.count && hz.all < hz.important && hz.important === hz.end, 'notification horizon is reported');
  // Одна справа має одну назву: у дні, у нагадуванні й у рядку «далі».
  const shopN = many.filter(n => n.cat === 'shopping' || n.id.endsWith('.mealprep')); expect(shopN.length > 1 && shopN.every(n => { const [, k, id] = n.id.split('.'); return sday(k).blocks.find(b => b.id === id).title === n.title; }), 'reminders use the name of the activity');
  expect(['23:50', '02:00'].every((h, i) => { const v = parse(N.view(S(i ? '2027-06-17' : '2027-06-16', h))); return v.isSleep !== false && v.next.t === 'Підйом'; }), 'night points at the same wake-up before and after midnight');
  // Відбиток віджета: змінюється лише від того, що віджет показує.
  const sg = () => parse(N.sig(S('2027-06-14', '05:00'))).sig, s0 = sg(); N.shopMark('x', 'have'); N.setPath('care.hair', '["Інше"]'); expect(sg() !== s0, 'today checklist changes the widget'); const s1 = sg(); N.shopMark('y', 'have'); N.setDay('2027-06-26', 'wake', '"10:00"'); expect(sg() === s1, 'shopping and far dates do not reload the widget');
  // Рік уперед: кожен день будується, підйом і сон додатні, також у дні зміни часу.
  let ok = true; for (let k = '2026-12-22', i = 0; i < 400; i++, k = next(k, 1)) { const x = parse(N.day(k, date('2026-12-22', '05:00'))), z = parse(N.sleep(k)); if (!x.blocks.length || x.blocks.some(b => !(b.eMs >= b.sMs)) || !(z.sleepMin > 120 && z.sleepMin < 1000)) ok = false; } expect(ok, 'a year of days');
  // Страви: кожна страва меню має кроки, таймер береться з тексту кроку, справи знають свій рецепт.
  N.init(text, null); const dishes = parse(N.dishes()), byId = Object.fromEntries(dishes.map(x => [x.id, x]));
  const menuIds = [0, 1, 2, 3, 4, 5, 6].flatMap(w => parse(N.meals(w)).menu.flatMap(m => m.dishes));
  expect(menuIds.length > 0 && menuIds.every(id => byId[id] && byId[id].steps.length >= 2), 'every menu dish has steps');
  expect(dishes.every(x => x.timers.length === x.steps.length && x.timers.every(n => Number.isInteger(n) && n >= 0) && x.pict), 'dish timers and pictures');
  const rice = dishes.find(x => x.id === 'demo-chicken'); if (rice) expect(rice.timers.join() === '0,900,480,240,0' && rice.days.join() === '1,2,3,4,5,6,0' && rice.role === 'lunch', 'timer comes from the step text');
  const meal = day('2026-12-14').blocks.filter(b => b.cat === 'meal' && b.dishes.length); expect(meal.length >= 2 && meal.every(b => b.dishes.every(id => byId[id])), 'meals link to their recipes');
  expect(day('2026-12-14').blocks.filter(b => b.cat !== 'meal' && b.cat !== 'cook').every(b => !b.dishes.length), 'other items have no recipe');
}