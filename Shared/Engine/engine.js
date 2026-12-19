// Daily: рушій розкладу. Чистий JS: однаковий код працює у віджеті, в екрані застосунку та в тестах.
function DailyEngine() {
  const DAYS = ['Неділя', 'Понеділок', 'Вівторок', 'Середа', 'Четвер', "П'ятниця", 'Субота'];
  const MON = ['січня', 'лютого', 'березня', 'квітня', 'травня', 'червня', 'липня', 'серпня', 'вересня', 'жовтня', 'листопада', 'грудня'];
  const CAT = {
    wake: ['Ранок', 'sunrise'], hygiene: ['Гігієна', 'drop'], face: ['Догляд', 'face.smiling'], hair: ['Волосся', 'comb'],
    meal: ['Їжа', 'fork.knife'], pack: ['Збори', 'backpack'], transport: ['Дорога', 'bus'], car: ['Дорога', 'car'],
    college: ['Коледж', 'graduationcap'], spanish: ['Іспанська', 'character.book.closed'], gym: ['Тренування', 'dumbbell'],
    home: ['Дім', 'house'], study: ['Навчання', 'book'], free: ['Вільний час', 'cup.and.saucer'], shopping: ['Закупівля', 'cart'],
    mealprep: ['Meal Prep', 'frying.pan'], prep: ['На завтра', 'checklist'], sleep: ['Сон', 'moon'], custom: ['Подія', 'calendar']
  };
  const STATUS = { planned: 'Заплановано', now: 'Зараз', done: 'Виконано', overdue: 'Прострочено', skipped: 'Пропущено', moved: 'Перенесено', cancelled: 'Скасовано', past: 'Минуло' };
  const FLAGS = { noCollege: 'Не йду в коледж', noGym: 'Не йду в зал', noSpanish: 'Іспанська скасована', sick: 'Хворію', car: 'Їду автомобілем', holiday: 'Вихідний / свято' };

  // ---------- час ----------
  const m = s => { const p = String(s).split(':'); return +p[0] * 60 + +(p[1] || 0); };
  const p2 = n => String(n).padStart(2, '0');
  const hm = x => { x = ((Math.round(x) % 1440) + 1440) % 1440; return p2(Math.floor(x / 60)) + ':' + p2(x % 60); };
  const clock = new Intl.DateTimeFormat('en-GB', { timeZone: 'Europe/Madrid', year: 'numeric', month: '2-digit', day: '2-digit', hour: '2-digit', minute: '2-digit', second: '2-digit', hourCycle: 'h23' });
  const civil = d => Object.fromEntries(clock.formatToParts(d).filter(p => p.type !== 'literal').map(p => [p.type, Number(p.value)]));
  const localUTC = d => { const p = civil(d); return Date.UTC(p.year, p.month - 1, p.day, p.hour, p.minute, p.second); };
  const keyOf = d => { const p = civil(d); return p.year + '-' + p2(p.month) + '-' + p2(p.day); };
  const dateAt = (key, min) => {
    const p = key.split('-'), nominal = Date.UTC(+p[0], +p[1] - 1, +p[2], 0, min);
    const before = nominal - 12 * 3600000, after = nominal + 12 * 3600000;
    const candidates = [before, after].map(t => nominal - (localUTC(new Date(t)) - t));
    const valid = candidates.filter(t => localUTC(new Date(t)) === nominal);
    return new Date(valid.length ? Math.min(...valid) : Math.max(...candidates));
  };
  const minOf = d => { const p = civil(d); return p.hour * 60 + p.minute; };
  const addDays = (key, n) => { const p = key.split('-'); return new Date(Date.UTC(+p[0], +p[1] - 1, +p[2] + n, 12)).toISOString().slice(0, 10); };
  const dowOf = key => new Date(key + 'T12:00:00Z').getUTCDay();
  const fmt1 = x => String(Math.round(x * 10) / 10).replace('.', ',');
  const dur = n => { n = Math.max(0, Math.round(n)); return n < 60 ? n + ' хв' : Math.floor(n / 60) + ' год' + (n % 60 ? ' ' + n % 60 + ' хв' : ''); };
  const clone = o => JSON.parse(JSON.stringify(o));
  const isObj = o => o && typeof o === 'object' && !Array.isArray(o);

  // Зберігаються лише відмінності від початкових налаштувань: оновлення бази не стирає правки.
  // Списки з id (засоби догляду) зливаються за id: нові засоби з оновлення додаються до збережених правок.
  const byId = x => Array.isArray(x) && x.length && x.every(o => isObj(o) && o.id != null);
  function merge(a, b) {
    if (byId(a) && byId(b)) { const r = a.map(o => { const s = b.find(q => q.id === o.id); return s ? merge(o, s) : o; }); b.forEach(s => { if (!a.some(o => o.id === s.id)) r.push(s); }); return r; }
    if (!isObj(a) || !isObj(b)) return b === undefined ? a : b; const r = {}; for (const k of new Set([...Object.keys(a), ...Object.keys(b)])) { if (isObj(b[k]) && b[k].$dailyDeleted === true && Object.keys(b[k]).length === 1) continue; r[k] = merge(a[k], b[k]); } return r; }
  function diff(a, b) {
    if (isObj(a) && isObj(b)) { const r = {}; for (const k of Object.keys(a)) if (!Object.prototype.hasOwnProperty.call(b, k)) r[k] = { $dailyDeleted: true }; for (const k in b) { const d = k in a ? diff(a[k], b[k]) : b[k]; if (d !== undefined) r[k] = d; } return Object.keys(r).length ? r : undefined; }
    return JSON.stringify(a) === JSON.stringify(b) ? undefined : b;
  }
  const newState = () => ({ days: {}, tasks: [], shop: { have: {}, bought: {}, extra: [], need: {} }, missing: [], events: [], alarm: null, undo: null });
  function open(defaults, saved) {
    saved = saved || {};
    const st = Object.assign(newState(), saved.state || {}); st.shop = Object.assign(newState().shop, st.shop || {});
    // Глибока копія: інакше правка масиву змінила б і початкові дані, і diff її не записав би.
    return { cfg: clone(merge(defaults, saved.cfg || {})), state: st };
  }
  const pack = (defaults, db) => ({ type: 'daily.backup', v: 1, cfg: diff(defaults, db.cfg) || {}, state: db.state });
  const dayS = (db, key) => db.state.days[key] || {};
  function dayW(db, key) {
    const d = db.state.days[key] || (db.state.days[key] = {}); d.b = d.b || {}; d.flags = d.flags || {};
    const lim = addDays(key, -30); for (const k in db.state.days) if (k < lim) delete db.state.days[k];
    return d;
  }

  // ---------- тип дня ----------
  function dayInfo(db, key) {
    const c = db.cfg.calendar, f = Object.assign({}, dayS(db, key).flags), dow = dowOf(key);
    const off = c.off.find(o => key >= o.from && key <= o.to);
    let kind = dow === 0 || dow === 6 ? 'weekend' : 'college', label = kind === 'weekend' ? 'Вихідний' : 'Навчальний день';
    if (off) { kind = off.kind; label = off.name; } else if (kind === 'college' && (key < c.start || key > c.end)) { kind = 'vacation'; label = 'Поза навчальним роком'; }
    if (f.holiday) { kind = 'holiday'; label = 'Вихідний / свято'; }
    if (f.sick) { label = 'Хворію'; }
    const college = kind === 'college' && !f.noCollege && !f.sick && !!db.cfg.college.hours[dow];
    const offDay = kind === 'vacation' || kind === 'holiday' || (kind === 'college' && !college);
    return { key, dow, kind, label, flags: f, college, offDay, weekend: dow === 0 || dow === 6 };
  }
  function session(db, key, what) {
    const i = dayInfo(db, key), c = db.cfg[what], ov = (dayS(db, key).over || {})[what], s = ov || c.sessions[i.dow];
    if (!s) return null;
    if (what === 'gym' && (i.flags.noGym || i.flags.sick)) return null;
    if (what === 'spanish' && i.flags.noSpanish) return null;
    if (i.offDay && !c.onOffDays) return null;
    return { s: m(s[0]), e: m(s[1]), name: s[2] || '' };
  }
  function lessons(db, key) {
    const i = dayInfo(db, key); if (!i.college) return null;
    const h = (dayS(db, key).over || {}).college || db.cfg.college.hours[i.dow], cancelled = dayS(db, key).noLesson || [];
    const all = (db.cfg.college.lessons[i.dow] || []).map((l, n) => Object.assign({ n }, l)).filter(l => l.ok && m(l.s) < m(l.e)).sort((a, b) => m(a.s) - m(b.s));
    const list = all.filter(l => !cancelled.includes(l.n));
    let s = m(h[0]), e = m(h[1]);
    if (all.length && cancelled.length && list.length) { if (cancelled.includes(all[0].n)) s = m(list[0].s); if (cancelled.includes(all[all.length - 1].n)) e = m(list[list.length - 1].e); }
    return { s, e, list };
  }

  // ---------- транспорт ----------
  function cityFor(db, key) {
    const t = db.cfg.cityBus; if (t.dates[key]) return { set: t.sets[t.dates[key]], stale: false, v: t.version };
    const w = dowOf(key), cls = d => (d === 0 || d === 6 ? String(d) : d === 5 ? '5' : '1'), ks = Object.keys(t.dates).sort().reverse();
    // Поза терміном чинності: останній відомий день того самого типу, не передсвятковий.
    const k = ks.find(x => dowOf(x) === w && !dayInfo(db, x).offDay) || ks.find(x => cls(dowOf(x)) === cls(w) && !dayInfo(db, x).offDay) || ks.find(x => dowOf(x) === w);
    return { set: t.sets[t.dates[k]], stale: true, v: t.version };
  }
  const metro = r => Object.assign({}, r, { dep: m(r.dep), arr: m(r.arr) });

  function planOut(db, key, opt) {
    const L = lessons(db, key); if (!L) return null; opt = opt || {};
    const T = db.cfg.transport, E = cityFor(db, key), ms = T.out.metro.map(metro), bus = E.set.outCity || [];
    const wk = x => ((T.altStop ? (x.alight || '').toLowerCase().indexOf(String(T.altStop).toLowerCase()) >= 0 : false) ? T.walkAlt || T.walkCollege : T.walkCollege);
    const fits = x => x.arr + wk(x) <= L.s;
    const mk = (b, x, how) => {
      const leave = how === 'walk' ? x.dep - T.walkStation - T.walkStop - T.safeTransfer : b ? b[0] - T.walkStop - 1 : (opt.nb || 0);
      const arrive = x.arr + wk(x);
      return { how, bus: b, metro: x, walk: wk(x), pass: x.dep + T.passOffset, leave, arrive, late: Math.max(0, arrive - L.s), spare: L.s - arrive, tight: arrive + T.spareCollege > L.s && arrive <= L.s, start: L.s, stale: E.stale, est: true };
    };
    if (opt.nb == null) {
      // Найпізніший рейс, з яким встигаєш до уроку. Якщо запас менший за налаштований, день позначається «впритул»,
      // а не переноситься на рейс на годину раніше: попередній ⟨metro⟩ їде о 06:00.
      const choices = ms.filter(fits).reverse().map(x => { const b = bus.filter(v => v[1] <= x.dep - T.safeTransfer).pop(); return b ? mk(b, x, 'bus') : null; }).filter(Boolean);
      const buffered = choices.find(p => p.spare >= T.spareCollege);
      if (buffered && (T.preferBuffer || buffered.leave >= m(db.cfg.week.wake[dowOf(key)]) + db.cfg.week.routineMin - 5)) return buffered;
      if (choices.length) { const primary = choices[0]; if (primary.tight && buffered) primary.earlier = buffered; return primary; }
      const x0 = ms[0], b0 = bus.filter(v => v[1] <= x0.dep - T.safeTransfer).pop() || bus[0]; return mk(b0, ms.find(v => v.dep >= b0[1]) || x0, 'bus');
    }
    if (opt.at === 'transfer') { const x = ms.find(v => v.dep + T.passOffset >= opt.nb + 1); return x ? mk(null, x, 'transfer') : null; }
    const cand = [], w = opt.at === 'stop' ? 0 : T.walkStop;
    const b = bus.find(v => v[0] >= opt.nb + w + (opt.at === 'stop' ? 1 : 0));
    if (b) { const x = ms.find(v => v.dep + T.passOffset >= b[1] + 1); if (x) cand.push(mk(b, x, 'bus')); }
    const xw = ms.find(v => v.dep >= opt.nb + T.walkStation + (opt.at === 'stop' ? 0 : T.walkStop) + 1); if (xw) cand.push(mk(null, xw, 'walk'));
    cand.sort((p, q) => p.metro.arr - q.metro.arr || (p.how === 'bus' ? -1 : 1));
    const r = cand[0]; if (r) { r.leave = Math.max(r.leave, opt.nb); r.replan = true; } return r || null;
  }
  function planRet(db, key, opt) {
    const L = lessons(db, key); if (!L) return null; opt = opt || {};
    const T = db.cfg.transport, E = cityFor(db, key), from = opt.nb != null ? opt.nb : L.e;
    let w = opt.at === 'stop' ? 0 : T.walkAlt || T.walkCollege;
    const ms = T.ret.metro.map(metro);
    let x = opt.at === 'transfer' ? null : ms.find(v => v.dep >= from + w + 1);
    // Час удома, який повідомив користувач, важливіший за оцінку Google: береться рейс, що з ним сходиться.
    const hb = opt.nb == null && !opt.at ? (T.homeBy || {})[dowOf(key)] : null, H = hb ? m(hb) : null;
    let user = false;
    if (H != null) { const y = ms.filter(v => v.dep >= from + 1 && v.arr + T.walkStop <= H).pop(); if (y && (!x || y.dep < x.dep)) { x = y; w = Math.min(w, y.dep - 1 - from); user = true; } }
    if (!x && opt.at !== 'transfer') return null;
    const at = x ? x.arr : from, c = (E.set.retAlt || []).find(v => v[0] >= at);
    let b = (E.set.retCity || []).find(v => v[0] >= at);
    if (user && b && b[1] + T.walkStop > H) b = null;
    const walkHome = at + T.walkStation + T.walkStop;
    const home = user ? H : b ? b[1] + T.walkStop : walkHome;
    const nx = x ? ms.find(v => v.dep > x.dep) : null;
    return { metro: x, bus: b || null, altCity: c || null, end: L.e, walk: w, leave: Math.max(from, x ? x.dep - w - 4 : from), wait: x ? x.dep - w - from : 0, home, walkHome, next: nx, stale: E.stale, replan: opt.nb != null, user };
  }

  function stepsOut(db, key, p) {
    const T = db.cfg.transport, O = T.out, w = p.walk || T.walkCollege, st = [];
    const uni = db.cfg.college.uniform[dowOf(key)];
    if (p.how === 'bus') {
      const t1 = Math.min(p.leave + T.walkStop, p.bus[0]);
      st.push({ k: 'walk', s: p.leave, e: t1, t: 'Вихід о ' + hm(p.leave), sub: 'До зупинки ' + T.walkStop + ' хв', items: [T.homeStop.name + ' (№' + T.homeStop.id + ')', O.bus.line + ' о ' + hm(p.bus[0]), uni ? 'Форма та ножі' : 'Телефон, ключі, проїзний'], ok: 'Вийшов' });
      st.push({ k: 'wait', s: t1, e: p.bus[0], t: O.bus.line + ' о ' + hm(p.bus[0]), sub: 'Напрямок: ' + O.bus.dir, items: [T.homeStop.name + ' (№' + T.homeStop.id + ')', 'Планове прибуття ' + hm(p.bus[0])], ok: 'Сів', timer: p.bus[0] });
      st.push({ k: 'ride', s: p.bus[0], e: p.bus[1], t: 'Вийти: ' + O.bus.alight, sub: O.bus.line + ', за маршрутом ' + O.bus.stops + ' зупинок', items: ['Орієнтовно о ' + hm(p.bus[1]), 'Далі ⟨metro⟩ ' + p.metro.line + ', та сама зупинка'], ok: 'Вийшов' });
    } else if (p.how === 'walk') {
      st.push({ k: 'walk', s: p.leave, e: p.metro.dep, t: 'Пішки до автовокзалу', sub: '⟨station⟩, ' + (T.walkStation + T.walkStop) + ' хв', items: ['⟨metro⟩ ' + p.metro.line + ' о ' + hm(p.metro.dep), '⟨bus⟩ на цей рейс не встигає'], ok: 'На місці', timer: p.metro.dep });
    }
    const boardT = p.how === 'walk' ? p.metro.dep : p.pass, s0 = p.how === 'walk' ? p.metro.dep : p.bus ? p.bus[1] : p.leave;
    if (p.how !== 'walk') st.push({ k: 'wait2', s: s0, e: boardT, t: '⟨metro⟩ ' + p.metro.line, sub: 'З автовокзалу о ' + hm(p.metro.dep) + ', тут ≈ ' + hm(boardT), items: [O.bus.alight, 'Пересадка: та сама зупинка, 0 м', 'Напрямок: ⟨dest⟩'], ok: 'Сів', timer: boardT });
    st.push({ k: 'ride2', s: boardT, e: p.metro.arr, t: 'Прибуття ≈ ' + hm(p.metro.arr), sub: '⟨metro⟩ ' + p.metro.line + ' до ⟨dest⟩', items: ['Вийти: ' + p.metro.alight, 'За маршрутом ' + p.metro.stops + ' зупинок', 'Перший урок о ' + hm(p.start)], ok: 'Вийшов' });
    st.push({ k: 'walk2', s: p.metro.arr, e: p.arrive, t: 'До корпусу ' + w + ' хв', sub: p.late ? 'Запізнення ≈ ' + dur(p.late) : p.tight ? 'Впритул: до уроку ' + dur(p.spare) : 'До уроку залишиться ' + dur(p.spare), items: ['Урок о ' + hm(p.start), 'Час пішки приблизний (Google Maps)'], ok: 'На місці' });
    return st;
  }
  function stepsRet(db, key, p) {
    const T = db.cfg.transport, R = T.ret, st = [];
    if (p.metro) {
      st.push({ k: 'walk', s: p.leave, e: p.metro.dep - 2, t: 'До зупинки ' + p.walk + ' хв', sub: R.board, items: ['⟨metro⟩ ' + p.metro.line + ' о ' + hm(p.metro.dep), 'Напрямок: ' + R.dir], ok: 'На зупинці' });
      st.push({ k: 'wait', s: p.metro.dep - 2, e: p.metro.dep, t: '⟨metro⟩ ' + p.metro.line + ' о ' + hm(p.metro.dep), sub: 'Напрямок: ' + R.dir, items: [R.board, p.next ? 'Наступний: ' + p.next.line + ' о ' + hm(m0(p.next.dep)) : 'Це останній рейс'], ok: 'Сів', timer: p.metro.dep });
      const al = p.metro.arr - 4;
      st.push({ k: 'ride', s: p.metro.dep, e: al, t: 'Вийти: ' + R.alight, sub: '⟨metro⟩ ' + p.metro.line + ', за маршрутом ' + p.metro.stops + ' зупинок', items: ['У ⟨cityIn⟩ до ' + hm(p.metro.arr), p.bus ? 'Далі ' + R.bus.line + ' о ' + hm(p.bus[0]) : 'Далі пішки ' + T.walkStation + ' хв'], ok: 'Вийшов' });
    }
    const s0 = p.metro ? p.metro.arr - 4 : p.leave;
    if (p.bus) {
      st.push({ k: 'wait2', s: s0, e: p.bus[0], t: R.bus.line + ' о ' + hm(p.bus[0]), sub: 'Напрямок: ' + R.bus.dir, items: [R.bus.board + ' (№' + R.bus.boardId + ')', 'Пересадка ≈ ' + R.bus.transferM + ' м', 'Пішки додому: ' + dur(T.walkStation + T.walkStop)], ok: 'Сів', timer: p.bus[0] });
      st.push({ k: 'ride2', s: p.bus[0], e: p.bus[1], t: 'Вийти: ' + R.bus.alight, sub: R.bus.line + ', за маршрутом ' + R.bus.stops + ' зупинки', items: ['Орієнтовно о ' + hm(p.bus[1])], ok: 'Вийшов' });
    }
    st.push({ k: 'walk2', s: Math.min(p.bus ? p.bus[1] : s0, p.home), e: p.home, t: p.user ? 'Додому' : 'Додому ' + (p.bus ? T.walkStop : T.walkStation + T.walkStop) + ' хв', sub: (p.user ? 'Вдома о ' : 'Вдома ≈ ') + hm(p.home), items: p.user ? ['Час удома за твоїми даними'].concat(p.bus ? ['За розкладом ⟨busco⟩ ≈ ' + hm(p.bus[1] + T.walkStop)] : []) : [], ok: 'Вдома' });
    return st;
  }
  const m0 = x => (typeof x === 'number' ? x : m(x));
  // Крок за планом часу або вручну підтверджений, який далі. Фактичне місце автобуса невідоме.
  function stepAt(steps, now, conf) { let i = steps.findIndex(x => now < x.e); if (i < 0) i = steps.length - 1; return Math.min(steps.length - 1, Math.max(i, conf ? conf.i : 0)); }

  // ---------- їжа ----------
  const ingText = (x) => x[0] + (x[1] != null ? ' ' + String(x[1]).replace('.', ',') + ' ' + x[2] : '');
  function mealInfo(db, key, meal) {
    const M = db.cfg.meals, miss = db.state.missing || [], sw = (dayS(db, key).swap || {})[meal.id];
    if (sw) return { title: sw, rows: [], ing: [], kcal: null, bzv: null, dishes: [], college: true, missing: [], full: true };
    const ds = (meal.d || []).map(id => Object.assign({ id }, M.dishes[id])).filter(d => d.name), fr = meal.f || [];
    const names = ds.map(d => d.name).concat(fr.map(f => (ds.length ? f[0].toLowerCase() : f[0])));
    let title = names.length > 1 ? names.slice(0, -1).join(', ') + ' та ' + names[names.length - 1].toLowerCase() : names[0] || 'Прийом їжі';
    const ing = [], out = []; let full = true;
    ds.forEach(d => { if (!d.ing.length) full = false; d.ing.forEach(x => { if (miss.includes(x[0])) { const alt = (M.alts || {})[x[0]]; out.push(x[0]); if (alt) ing.push([alt, null, '', 1]); } else ing.push(x); }); });
    fr.forEach(x => { if (miss.includes(x[0])) out.push(x[0]); else if (x[1] != null || ds.length) ing.push(x); });
    // Після зміни рецепта початкова калорійність уже не точна.
    // Калорійність прийому з PDF; якщо чогось немає вдома, перерахунок за довідником PDF.
    let k = meal.k ? meal.k.slice() : ds.length === 1 && !fr.length && ds[0].k ? ds[0].k.slice() : null, approx = false;
    if (k && out.length) { const R0 = M.ref || {}; ds.forEach(d => d.ing.concat([]).forEach(x => { if (miss.includes(x[0]) && R0[x[0]] && x[1] != null) for (let j = 0; j < 4; j++) k[j] -= R0[x[0]][j] * x[1] / 100; })); fr.forEach(x => { if (miss.includes(x[0]) && R0[x[0]] && x[1] != null) for (let j = 0; j < 4; j++) k[j] -= R0[x[0]][j] * x[1] / 100; }); approx = true; }
    if (k && out.some(name => !(M.ref || {})[name])) k = null;
    const kcal = k ? Math.round(k[0]) : ds.length === 1 && !out.length && !fr.length ? ds[0].kcal || null : null, bzv = k ? k.slice(1).map(v => Math.round(v * 10) / 10) : null;
    const txt = ing.filter(x => x[1] != null || x[3]).map(ingText), rows = [];
    if (txt.length <= 3) rows.push(...txt); else for (let i = 0; i < txt.length; i += 2) rows.push(txt[i] + (txt[i + 1] ? ' · ' + txt[i + 1] : ''));
    if (out.length) rows.unshift('Немає вдома: ' + out.join(', '));
    if (!full && !rows.length) rows.push('Грамування: додай із PDF');
    return { title, rows: rows.slice(0, 4), ing, kcal, bzv, approx, dishes: ds, missing: out, full };
  }

  // ---------- догляд ----------
  function careList(db, name, ctx) {
    const C = db.cfg.care;
    return (C[name] || []).map(x => {
      if (x[0] !== '@') return x; const id = x.slice(1);
      if (id === 'shower') return ctx && ctx.showered ? null : 'Душ, якщо ще не приймав';
      if (id === 'alarm') return alarmText(db, ctx && ctx.key);
      const p = C.products.find(q => q.id === id); return p && !p.off && (!p.medication || p.confirmed === true) ? p.short || p.name : null;
    }).filter(Boolean);
  }
  function alarmText(db, key) {
    const a = alarmPlan(db, addDays(key || keyOf(new Date()), 1)), r = db.state.alarm;
    if (a.wake == null) return 'Завтра без будильника';
    return 'Будильник ' + hm(a.wake) + (r && r.date === a.date && r.ok ? ', підтверджено' : ': перевір у Годиннику');
  }

  // ---------- підйом ----------
  function wakeFor(db, key) {
    const i = dayInfo(db, key), W = db.cfg.week.wake, d = dayS(db, key), off = i.offDay && !i.weekend;
    const base = m(off ? W.off : W[i.dow]), out = { base, wake: base, rec: base, leave: null, short: false, off };
    const r = db.cfg.week.routineMin + ((db.cfg.week.hairWashDays || []).includes(i.dow) ? db.cfg.week.hairWashExtra : 0);
    if (i.college) {
      out.leave = i.flags.car ? lessons(db, key).s - db.cfg.transport.carMin - db.cfg.transport.carSpare : planOut(db, key).leave;
      out.rec = Math.min(base, Math.floor((out.leave - r) / 5) * 5); if (out.leave - base >= r - 5) out.rec = base;
      out.short = out.leave - base < r - 5;
      // Підйом, який користувач залишив свідомо: без порад змінити будильник.
      if ((db.cfg.week.wakeKeep || []).includes(i.dow)) out.rec = base;
      if (db.cfg.alarms.policy === 'auto') out.wake = out.rec;
    }
    if (d.wake) out.wake = m(d.wake);
    return out;
  }
  function bedFor(db, key) { const B = db.cfg.week.bed, i = dayInfo(db, key), n = dayInfo(db, addDays(key, 1)); return m(i.offDay && (n.offDay || n.weekend) ? B.off : B[i.dow]); }
  function alarmPlan(db, key) {
    const i = dayInfo(db, key), w = wakeFor(db, key), A = db.cfg.alarms, lab = A.labels[i.dow], labels = [...new Set(Object.values(A.labels))];
    const ov = dayS(db, key).wake, silent = w.off && !A.offDayAlarm && !ov, same = !silent && w.wake === m(db.cfg.week.wake[i.dow]);
    const once = !silent && !same ? hm(w.wake) : '';
    return { date: key, day: DAYS[i.dow], on: labels.filter(x => x !== lab || same), off: same ? [] : [lab], once, onceLabel: A.onceLabel, wake: silent ? null : w.wake, recommended: hm(w.rec), expect: same ? lab : once ? A.onceLabel : '', reason: i.label };
  }

  // ---------- побудова дня ----------
  function buildDay(db, key, now) {
    const C = db.cfg, i = dayInfo(db, key), d = dayS(db, key), S = d.b || {}, G = C.gym, out = [];
    if (now == null) now = -1;
    const closed = id => S[id] && ['done', 'skipped', 'cancelled'].includes(S[id].st);
    const add = (id, cat, title, s, e, type, x) => { const b = Object.assign({ id, cat, title, s, e, type, items: [], sub: '' }, x || {}); b.s0 = s; out.push(b); return b; };
    const w = wakeFor(db, key), wash = (C.week.hairWashDays || []).includes(i.dow), menu = C.meals.menu[i.dow] || [];
    let wake = d.woke != null && d.woke >= 180 && d.woke < 900 ? d.woke : w.wake;
    const L = lessons(db, key), car = i.flags.car;
    let home = null, leave = null, arrive = null, pOut = null, pRet = null; const warn = [];

    // Дорога до коледжу
    if (L) {
      if (car) { leave = L.s - C.transport.carMin - C.transport.carSpare; arrive = L.s - C.transport.carSpare; }
      else { pOut = planOut(db, key, d.out); if (pOut) { leave = pOut.leave; arrive = pOut.arrive; } }
      if (!d.out && !car && pOut && wake > leave - 8) { const r = planOut(db, key, { nb: wake + 12 }); if (r) { pOut = r; leave = r.leave; arrive = r.arrive; } }
    }
    // Ранок
    const mk = (id, cat, title, s, e, items, x) => add(id, cat, title, s, e, 'flex', Object.assign({ items, group: 'am' }, x));
    const br = menu.find(x => x.role === 'breakfast');
    const meal = (x, s, e, o) => { const q = mealInfo(db, key, x); return add('meal-' + x.id, 'meal', q.title, s, e, 'flex', Object.assign({ items: q.rows, meal: x, sub: q.kcal ? (q.approx ? '≈ ' : '') + q.kcal + ' ккал' + (q.bzv ? ' · Б ' + fmt1(q.bzv[0]) + ' Ж ' + fmt1(q.bzv[1]) + ' В ' + fmt1(q.bzv[2]) : '') : '' }, o)); };
    const uni = C.college.uniform[i.dow], packI = careList(db, 'pack').concat(uni ? ['Кухарська форма та ножі'] : uni === null && L ? ['Форма та ножі, якщо практика'] : []);
    const hairI = careList(db, wash ? 'hairWash' : 'hair'), hairT = wash ? 5 + C.week.hairWashExtra : 5;
    if (L && leave != null) {
      const av = leave - wake, full = 35 + hairT;
      if (av >= full * 0.62) {
        const k = Math.min(1, av / full), t = n => Math.max(2, Math.round(n * k)); let c = wake;
        mk('wake', 'wake', 'Прокидайся', c, c += t(5), careList(db, 'wake'));
        mk('hyg-am', 'hygiene', 'Ранкова гігієна', c, c += t(5), careList(db, 'hygieneAM'));
        mk('face-am', 'face', 'Догляд за обличчям', c, c += t(5), careList(db, 'faceAM'));
        const pk = leave - t(10), bf = br ? pk - t(10) : pk;
        mk('hair', 'hair', wash ? 'Помити й укласти волосся' : 'Волосся', c, bf, hairI);
        if (br) meal(br, bf, pk, { group: 'am' });
        mk('pack', 'pack', 'Збирайся', pk, leave, packI);
      } else {
        const a = wake + Math.max(3, Math.round((leave - wake) * 0.55));
        mk('wake', 'wake', 'Прокидайся', wake, wake + 2, careList(db, 'wake'));
        mk('hyg-am', 'hygiene', 'Коротка гігієна', wake + 2, a, ['Почистити зуби та язик', 'Вмитися, очистити обличчя'].concat(careList(db, 'faceAM').slice(-1)), { short: true });
        mk('pack', 'pack', 'Збирайся', a, leave, ['Одягнутися, дезодорант', 'Телефон, ключі, проїзний, рюкзак'].concat(br ? ['Сніданок із собою: ' + mealInfo(db, key, br).title] : []).concat(uni ? ['Форма та ножі'] : []), { short: true });
      }
    } else {
      let c = wake;
      mk('wake', 'wake', 'Прокидайся', c, c += 5, careList(db, 'wake'));
      mk('hyg-am', 'hygiene', 'Ранкова гігієна', c, c += 5, careList(db, 'hygieneAM'));
      mk('face-am', 'face', 'Догляд за обличчям', c, c += 5, careList(db, 'faceAM'));
      mk('hair', 'hair', wash ? 'Помити й укласти волосся' : 'Волосся', c, c += hairT, hairI);
      if (br) { const s = Math.max(c, m(br.t)); meal(br, s, s + 20); }
    }
    // Коледж
    if (L && leave != null) {
      if (car) add('out', 'car', 'Автомобілем до ⟨dest⟩', leave, arrive, 'fixed', { sub: 'У дорозі ≈ ' + C.transport.carMin + ' хв', items: ['Урок о ' + hm(L.s)] });
      else { const st = stepsOut(db, key, pOut); add('out', 'transport', 'Дорога до коледжу', leave, arrive, 'fixed', { steps: st, plan: pOut, way: 'out' }); }
      const early = S.college && S.college.st === 'done' ? S.college.at : null, E = early != null ? Math.max(early, L.s) : L.e;
      if (arrive < L.s) add('before', 'college', 'Перший урок о ' + hm(L.s), arrive, L.s, 'fixed', { items: L.list[0] ? [L.list[0].name] : [], nofeed: true });
      const ord = C.college.order[i.dow] || [];
      if (L.list.length) {
        let p = L.s;
        const SN = C.college.subjectNames || {};
        // Після «Вийшов раніше» наступні уроки не показуються, поточний обрізається.
        L.list.forEach((l, n) => { const s = m(l.s), e = Math.min(m(l.e), E); if (s >= E) return; if (s > p) add('break' + n, 'college', 'Перерва', p, s, 'fixed', { items: [], brk: true }); add('les' + l.n, 'college', l.name, s, e, 'fixed', { lesson: l.n, sub: SN[l.name] && SN[l.name] !== l.name ? SN[l.name] : '', timer: e }); p = Math.max(p, e); });
        if (p < E) add('college', 'college', 'Коледж', p, E, 'fixed', { timer: E });
      } else add('college', 'college', 'Заняття', L.s, E, 'fixed', { timer: L.e, sub: 'Розклад уроків ще не підтверджено', items: ['Предмети: ' + ord.join(', ')].concat(uni ? ['Сьогодні форма та ножі'] : []) });
      menu.filter(x => x.role === 'snack').forEach(x => { const s = m(x.t); if (s >= L.s && s < E) meal(x, s, s + 15, { over: true, atCollege: true }); });
      if (car) { home = E + C.transport.carMin; add('ret', 'car', 'Автомобілем додому', E, home, 'fixed', { sub: 'У дорозі ≈ ' + C.transport.carMin + ' хв' }); }
      else {
        pRet = planRet(db, key, d.ret || (early != null ? { nb: E } : null));
        if (pRet) { home = pRet.home; add('ret', 'transport', 'Дорога додому', d.ret ? Math.min(d.ret.nb, pRet.leave) : E, home, 'fixed', { steps: stepsRet(db, key, pRet), plan: pRet, way: 'ret' }); }
        else { home = E + 90; add('ret', 'transport', 'Дорога додому', E, home, 'fixed', { sub: 'Рейсів ⟨metro⟩ за розкладом немає', items: ['Перевір маршрут у Google Maps'] }); }
      }
      const r = S.ret; if (r && r.st === 'done') home = r.at;
      if (br && !out.some(b => b.id === 'meal-' + br.id)) {
        const windows = out.filter(b => b.id === 'before' || b.brk).map(b => [b.s, b.e]);
        const occupied = out.filter(b => b.cat === 'meal');
        let slot = null;
        for (const [start, end] of windows) {
          let s = Math.max(start, m(br.t));
          for (const b of occupied.sort((a, b) => a.s - b.s)) {
            if (s < b.e && s + 10 > b.s) s = b.e;
          }
          if (end - s >= 10) { slot = [s, Math.min(end, s + 15)]; break; }
        }
        if (slot) {
          meal(br, slot[0], slot[1], { over: true, atCollege: true });
          warn.push('Сніданок перенесено на ' + hm(slot[0]) + ': зранку мало часу до виходу. Візьми його із собою.');
        } else {
          const s = Math.max(home == null ? L.e : home, m(br.t));
          meal(br, s, s + 15);
          warn.push('Не вистачає часу для сніданку до уроків. Заплановано на ' + hm(s) + '; за можливості поїж раніше.');
        }
      }
    }
    // Іспанська
    const sp = session(db, key, 'spanish'), gy = session(db, key, 'gym');
    // Обід
    const lu = menu.find(x => x.role === 'lunch');
    if (lu) {
      let s = m(lu.t), e;
      // Довге очікування ⟨metro⟩ після уроків, а вдома пізніше за обід: обід із собою в коледжі.
      const atCol = L && pRet && pRet.metro && !car && home != null && home + 3 > s && pRet.wait >= 40 && !d.ret && !(S.college && S.college.st === 'done');
      if (atCol) { s = L.e + 5; e = s + 30; meal(lu, s, e, { dep: 'lunch', atCollege: true, over: true, sub: 'Обід із собою, поки чекаєш ⟨metro⟩ о ' + hm(pRet.metro.dep) }); }
      else { if (home != null) s = Math.max(s, home + 3); if (gy && s < gy.e && s > gy.s) s = gy.e + G.walkMin + G.showerMin;
      e = s + 30;
      if (sp && s < sp.s && e > sp.s - 3) { e = sp.s - 3; if (e - s < 12 && home != null) s = Math.max(home + 2, sp.s - 23); }
      if (sp && s >= sp.s && s < sp.e) { s = sp.e + 5; e = s + 30; }
      meal(lu, s, Math.max(s + 5, e), { dep: 'lunch' }); }
    }
    if (sp) {
      const lb = out.find(b => b.dep === 'lunch'); let ps = sp.s - C.spanish.prepMin, pe = sp.s;
      // Якщо обід впритул до уроку, підготовка стає перед обідом.
      if (lb && lb.s < sp.s && lb.e > ps) { const q = lb.s - C.spanish.prepMin; if (home == null || q >= home) { ps = q; pe = lb.s; } else { ps = lb.e; pe = sp.s; } }
      if (home != null && ps < home) ps = home;
      if (pe - ps >= 3) add('sp-prep', 'spanish', 'Підготовка до іспанської', ps, pe, 'flex', { items: C.spanish.items, sub: 'Урок о ' + hm(sp.s) });
      if (home != null && home > sp.s - 5) warn.push('Іспанська о ' + hm(sp.s) + ', а вдома ≈ ' + hm(home) + '. Дорога з коледжу перетинається з уроком.');
      const sd = S.spanish; add('spanish', 'spanish', 'Іспанська', sp.s, sd && sd.st === 'done' ? Math.max(sp.s, Math.min(sp.e, sd.at)) : sp.e, 'fixed', { quiet: true, big: true });
    }
    // Тренування
    let gymEnd = null;
    if (gy) {
      const g = S.gym || {}, off = g.st === 'skipped' || g.st === 'cancelled', done = g.st === 'done';
      const ps = gy.s - G.walkMin - G.prepMin;
      add('gym-prep', 'gym', gy.name + ' о ' + hm(gy.s), ps, gy.s - G.walkMin, 'flex', { items: G.items, sub: 'Вихід із дому о ' + hm(gy.s - G.walkMin), hide: off });
      add('gym-go', 'gym', 'До залу', gy.s - G.walkMin, gy.s, 'flex', { sub: G.place + ', ' + G.walkMin + ' хв', items: [gy.name + ' о ' + hm(gy.s)], hide: off });
      const limit = gy.e + 150, over = !done && !off && now > gy.e && now < limit;
      const endAt = done ? Math.max(g.at, gy.s) : over ? now : gy.e;
      add('gym', 'gym', gy.name, gy.s, done ? endAt : Math.max(gy.e, endAt), 'manual', { place: G.place, planEnd: gy.e, over, limit, big: true, until: limit });
      if (!off) {
        gymEnd = endAt; const h = endAt + G.walkMin, q = h + G.showerMin;
        add('gym-home', 'home', 'Повернутися додому', endAt, h, 'flex', { sub: G.walkMin + ' хв', items: ['Душ', 'Далі їжа'], group: 'post' });
        add('shower', 'hygiene', 'Душ', h, q, 'flex', { items: ['Прийняти душ', 'Чистий одяг'], group: 'post' });
        const dn = menu.find(x => x.role === 'dinner'); if (dn && gy.s > 840) meal(dn, q, q + 30, { group: 'post', dep: 'dinner' });
        const lb = out.find(b => b.dep === 'lunch'); if (lb && lb.s < q && lb.s >= gy.s) { lb.s = q; lb.e = q + 30; }
      }
    }
    // Решта їжі
    menu.forEach(x => {
      if (x.role === 'breakfast' || x.role === 'lunch' || out.some(b => b.id === 'meal-' + x.id)) return;
      let s = m(x.t); if (home != null && L && s >= L.e && s < home && !x.go) s = home + 5;
      if (x.role === 'dinner' && sp && s >= sp.s && s < sp.e) s = sp.e + 5;
      // Фруктовий перекус без страви не зсуває інші справи (напр. збори в зал).
      meal(x, s, s + (x.role === 'dinner' ? 30 : 15), x.go && L ? { over: true, atCollege: true, sub: 'Після уроків, дорогою до зупинки' } : { over: x.role === 'snack' && !(x.d || []).length });
    });
    // Закупівля і Meal Prep
    if (!i.flags.sick) {
      const a = C.chores.shopping; if (a.day === i.dow) { const lb = out.find(b => b.dep === 'lunch'), s = Math.max(m(a.start), lb ? lb.e : 0); add('shopping', 'shopping', 'Закупівля на тиждень', s, S.shopping && S.shopping.st === 'done' ? Math.max(s, S.shopping.at) : s + m(a.end) - m(a.start), 'manual', { sub: a.stores.join(', '), items: shopList(db, key).filter(x => !x.have && !x.bought).slice(0, 4).map(x => x.text), until: 1290 }); }
      const p = C.chores.mealprep; if (p.day === i.dow) { const st = (S.mealprep || {}).step || 0; add('mealprep', 'mealprep', 'Meal Prep', m(p.start), S.mealprep && S.mealprep.st === 'done' ? Math.max(m(p.start), S.mealprep.at) : Math.max(m(p.end), m(p.end) + ((S.mealprep || {}).ext || 0)), 'manual', { items: p.steps.slice(st, st + 4), sub: 'Етап ' + (st + 1) + ' з ' + p.steps.length, stepN: st, until: 1260 }); menu.forEach(x => { const b = out.find(q => q.id === 'meal-' + x.id); if (b && b.s >= m(p.start) && b.s < m(p.end)) b.over = true; }); }
    }
    // Власні події
    (db.state.events || []).filter(x => evOn(x, key)).forEach(x => add('ev-' + x.id, 'custom', x.name, m(x.s), m(x.e), 'fixed', { sub: x.place || '', items: x.note ? [x.note] : [] }));
    // Вечір
    const bed = bedFor(db, key), sh = bed - C.week.eveningLead, showered = (S.shower && S.shower.st === 'done') || (gy && S.shower === undefined && gymEnd != null && !closed('shower') && S.gym && S.gym.st === 'done' && now > gymEnd + G.walkMin + G.showerMin);
    const nx = addDays(key, 1), ni = dayInfo(db, nx), nuni = ni.college ? C.college.uniform[ni.dow] : false;
    const ev = (id, cat, title, s, e, items) => add(id, cat, title, s, e, 'flex', { items, group: 'pm' });
    ev('prep', 'prep', 'Підготовка до завтра', sh, sh + 15, (ni.college ? [tomorrowLine(db, nx)].concat(careList(db, 'tomorrow').slice(1)) : careList(db, 'tomorrow').slice(2)).concat(nuni ? ['Форма та ножі'] : nuni === null ? ['Форма та ножі, якщо практика'] : []));
    ev('hyg-pm', 'hygiene', 'Вечірня гігієна', sh + 15, sh + 25, careList(db, 'hygienePM', { showered }));
    ev('face-pm', 'face', 'Вечірній догляд', sh + 25, sh + 35, careList(db, 'facePM'));
    ev('presleep', 'sleep', 'Підготовка до сну', sh + 35, bed, careList(db, 'presleep', { key }));
    const nw = alarmPlan(db, nx);
    add('sleep', 'sleep', 'Сон', bed, 1440, 'fixed', { quiet: true, sub: nw.wake == null ? 'Завтра без будильника' : 'Підйом о ' + hm(nw.wake) });
    add('night', 'sleep', 'Сон', 0, wake, 'fixed', { quiet: true, sub: 'Підйом о ' + hm(wake) });

    let R = out.filter(b => !b.hide && b.e > b.s);
    // Відкладання та зсув залежних гнучких справ
    R.forEach(b => { const x = S[b.id]; if (x && x.shift) { b.s += x.shift; b.e += x.shift; b.moved = true; } if (x && x.ext && b.id !== 'mealprep' && b.id !== 'gym') b.e += x.ext; });
    R.sort((a, b) => a.s - b.s || a.e - b.e);
    const hard = R.filter(b => (b.type === 'fixed' || b.type === 'manual') && !closed(b.id));
    let pe = 0;
    R.filter(b => !b.over && b.type === 'flex' && !closed(b.id)).forEach(b => {
      const n = b.e - b.s; if (b.s < pe) { b.s = pe; b.e = pe + n; }
      for (let z = 0; z < 4; z++) { const h = hard.find(x => x.s < b.e && x.e > b.s && x.id !== 'sleep' && !(b.group === 'am')); if (!h) break; if (h.s - b.s >= 5) { b.e = h.s; break; } b.s = h.e; b.e = h.e + n; }
      pe = Math.max(pe, b.e);
    });
    // Виконане раніше звільняє час; ланцюжок рутини переходить далі одразу.
    R.forEach(b => { const x = S[b.id]; if (x && x.st === 'done' && x.at != null && x.at < b.e) b.e = Math.max(b.s, x.at); });
    R.sort((a, b) => a.s - b.s || a.e - b.e);
    R.forEach((b, n) => {
      const x = S[b.id]; if (!(b.group && x && (x.st === 'done' || x.st === 'skipped') && x.at != null)) return;
      const q = R.slice(n + 1).find(y => y.group === b.group && !closed(y.id)); if (q && x.at < q.s && R.filter(y => y.group === b.group && y.s < q.s).every(y => closed(y.id))) { const n2 = q.e - q.s; q.s = x.at; if (b.group === 'post') q.e = q.s + n2; }
    });
    if (gymEnd != null && S.gym && S.gym.st === 'done') { let c = null; R.filter(b => b.group === 'post').sort((a, b) => a.s - b.s).forEach(b => { if (closed(b.id)) return; if (c != null && b.s > c) { const n = b.e - b.s; b.s = c; b.e = c + n; } c = b.e; }); }
    // Вільні проміжки
    const busy = R.filter(b => !(closed(b.id) && b.type !== 'x' && (S[b.id].st !== 'done'))).map(b => [b.s, b.e]).sort((a, b) => a[0] - b[0]);
    let c = 0; const gaps = []; busy.forEach(([s, e]) => { if (s > c) gaps.push([c, s]); c = Math.max(c, e); }); if (c < 1440) gaps.push([c, 1440]);
    const ts = openTasks(db, key);
    gaps.forEach(([s, e]) => { if (e - s < 1) return; if (ts.length && e - s >= 15 && s >= wake) R.push({ id: 'free' + s, cat: 'study', title: ts[0].title, s, e, type: 'flex', items: ts.slice(1, 4).map(taskLine), sub: ts[0].due ? 'До ' + shortDate(ts[0].due) : 'Можна зробити зараз', task: ts[0].id, gap: true }); else R.push({ id: 'free' + s, cat: 'free', title: 'Вільний час', s, e, type: 'flex', items: [], sub: 'До ' + hm(e), gap: true }); });
    R.sort((a, b) => a.s - b.s || a.e - b.e);
    R.forEach(b => { b.st = status(b, S[b.id], now); b.at = S[b.id] && S[b.id].at; });
    if (pOut && pOut.tight) warn.unshift('Дорога впритул: у коледжі о ' + hm(pOut.arrive) + ', урок о ' + hm(pOut.start) + '. Час пішки приблизний.' + (pOut.earlier ? ' Рейс із запасом: вихід о ' + hm(pOut.earlier.leave) + ', підйом приблизно о ' + hm(pOut.earlier.leave - db.cfg.week.routineMin) + '.' : ''));
    if (pOut && pOut.late) warn.unshift('За розкладом запізнення ≈ ' + dur(pOut.late) + '.');
    return { key, info: i, blocks: R, wake: w, wakeAt: wake, out: pOut, ret: pRet, home, bed, warn };
  }
  // Власна подія: разова або повторювана (щодня, щотижня, у будні), з винятками й кінцевою датою.
  function evOn(x, key) {
    if (!x || !x.date || key < x.date || (x.until && key > x.until) || (x.skip || []).includes(key)) return false;
    const w = dowOf(key); return !x.rep || x.rep === 'none' ? x.date === key : x.rep === 'daily' ? true : x.rep === 'weekly' ? w === dowOf(x.date) : x.rep === 'weekdays' ? w >= 1 && w <= 5 : false;
  }
  function status(b, x, now) {
    if (x && x.st) return x.st === 'done' && now >= 0 && x.at > now ? 'now' : x.st;
    if (now < b.s) return b.moved ? 'moved' : 'planned';
    if (now < b.e || (b.type === 'manual' && now < b.until)) return 'now';
    return b.type === 'fixed' || b.gap ? 'past' : 'overdue';
  }
  const shortDate = k => +k.slice(8) + ' ' + MON[+k.slice(5, 7) - 1];
  const taskLine = t => t.title + (t.due ? ' (до ' + shortDate(t.due) + ')' : '');
  function openTasks(db, key) { const r = { high: 0, mid: 1, low: 2 }; return (db.state.tasks || []).filter(t => !t.done && (!t.from || t.from <= key)).sort((a, b) => (a.due && a.due < key ? 0 : 1) - (b.due && b.due < key ? 0 : 1) || (r[a.prio] || 1) - (r[b.prio] || 1) || String(a.due || '9').localeCompare(String(b.due || '9'))); }
  function tomorrowLine(db, key) { const L = lessons(db, key), p = planOut(db, key), car = dayInfo(db, key).flags.car; return L ? 'Завтра ' + hm(L.s) + '–' + hm(L.e) + (p && !car ? ', вихід о ' + hm(p.leave) : '') : 'Завтра без коледжу'; }

  // ---------- що зараз ----------
  const isClosed = b => ['done', 'skipped', 'cancelled'].includes(b.st);
  function resolve(db, key, now) {
    const D = buildDay(db, key, now), B = D.blocks, live = B.filter(b => !isClosed(b));
    const man = live.filter(b => b.type === 'manual' && b.s <= now && now < b.until).sort((a, b) => b.s - a.s)[0];
    const inn = live.filter(b => b.s <= now && now < b.e).sort((a, b) => (b.over ? 1 : 0) - (a.over ? 1 : 0) || (a.gap ? 1 : 0) - (b.gap ? 1 : 0) || (b.steps ? 1 : 0) - (a.steps ? 1 : 0) || b.s - a.s);
    let cur = inn[0] || null;
    if (cur && cur.meal && cur.meal.go) cur = inn.find(b => b.way === 'ret' || b.way === 'out') || cur;
    if (man && !(cur && cur.over && man.id !== 'gym') && !(cur && cur.type === 'fixed' && !cur.gap) && (man.id === 'gym' || now < man.e || !cur || cur.gap)) cur = man;
    if (!cur) cur = { id: 'free', cat: 'free', title: 'Вільний час', s: now, e: 1440, type: 'flex', items: [], sub: '', gap: true, st: 'now' };
    const after = live.filter(b => b !== cur && !b.gap && b.s > now && !(cur.type === 'fixed' && !cur.over && cur.id !== 'college' && b.s < cur.e && !b.over)).sort((a, b) => a.s - b.s);
    return { D, cur, next: after[0] || null, after, live };
  }

  // ---------- модель віджета ----------
  function view(db, date) {
    const key = keyOf(date), now = minOf(date), R = resolve(db, key, now), b = R.cur, D = R.D, d = dayS(db, key), C = db.cfg;
    const v = { key, now, id: b.id, cat: b.cat, icon: CAT[b.cat][1], day: DAYS[D.info.dow], date: +key.slice(8) + ' ' + MON[+key.slice(5, 7) - 1], label: CAT[b.cat][0], time: hm(b.s) + '–' + hm(b.e), title: b.title, sub: b.sub || '', items: (b.items || []).slice(0, 4), big: false, actions: [], note: '', timer: null, until: null, mode: D.info.label };
    let edge = Math.min(b.e > now ? b.e : 1440, R.next ? R.next.s : 1440);
    if (b.steps) {
      const i = stepAt(b.steps, now, (d.legs || {})[b.way]), s = b.steps[i], p = b.plan;
      Object.assign(v, { title: s.t, sub: s.sub, items: s.items.slice(0, 3), time: s.e > now ? hm(s.s) + '–' + hm(s.e) : 'з ' + hm(s.s), step: i, icon: s.k.startsWith('walk') ? 'figure.walk' : 'bus', timer: s.timer && s.timer > now ? s.timer : null });
      if (b.way === 'ret' && now < p.leave && !(d.legs || {}).ret) v.sub = 'Вийти з корпусу о ' + hm(p.leave), v.icon = 'figure.walk';
      v.note = p.stale ? 'Розклад ⟨busco⟩ може бути неактуальним' : 'За плановим розкладом';
      v.actions = [{ id: 'leg', arg: b.way, t: s.ok, main: true, icon: 'checkmark' }, { id: 'map', t: 'Маршрут', icon: 'map', url: b.way === 'out' ? C.transport.links.gout : C.transport.links.gret }];
      edge = Math.min(edge, s.e > now ? s.e : 1440);
    } else if (b.id === 'gym') {
      v.big = true; v.time = hm(b.s) + ' – ' + hm(b.planEnd); v.sub = b.place; v.items = [];
      if (now >= b.planEnd) v.note = 'план минув';
      v.actions = [{ id: 'finish', arg: 'gym', t: 'Закінчив тренування', main: true, icon: 'checkmark' }]; edge = now < b.planEnd ? b.planEnd : now + 15;
    } else if (b.id === 'spanish') { v.big = true; v.time = hm(b.s) + ' – ' + hm(b.e); v.sub = ''; v.items = []; v.actions = [{ id: 'finish', arg: 'spanish', t: 'Завершити', icon: 'checkmark' }]; }
    else if (b.cat === 'college') { v.timer = b.timer || null; if (b.lesson != null) v.items = []; if (b.id !== 'before') v.actions = [{ id: 'finish', arg: 'college', t: 'Вийшов раніше', icon: 'arrow.right' }]; }
    else if (b.cat === 'sleep' && b.id !== 'presleep') { v.actions = []; if (b.id === 'night' || b.id === 'sleep') v.time = ''; }
    else if (b.type === 'manual') {
      if (now >= b.e) v.note = 'Плановий час минув';
      v.actions = [{ id: b.id === 'mealprep' && b.stepN < C.chores.mealprep.steps.length - 1 ? 'step' : 'finish', arg: b.id, t: b.id === 'mealprep' && b.stepN < C.chores.mealprep.steps.length - 1 ? 'Етап готовий' : 'Завершити', main: true, icon: 'checkmark' }, { id: 'extend', arg: b.id, n: 30, t: '+30 хв', icon: 'clock' }]; if (now >= b.e) edge = now + 15;
    } else if (b.gap) { if (b.task) v.actions = [{ id: 'task', arg: b.task, t: 'Виконано', main: true, icon: 'checkmark' }]; v.time = 'до ' + hm(b.e >= 1440 ? 1439 : b.e); if (b.cat === 'free') v.sub = R.next ? 'До наступної справи ' + dur(R.next.s - now) : ''; }
    else v.actions = [{ id: 'done', arg: b.id, t: 'Виконано', main: true, icon: 'checkmark' }, { id: 'snooze', arg: b.id, n: 10, t: '+10 хв', icon: 'clock' }];
    if (b.over && b.atCollege) v.label = 'Їжа · перерва';
    const u = db.state.undo; if (u && u.key === key && now - u.min >= 0 && now - u.min <= 5 && v.actions.length < 3 && !v.big) v.actions.push({ id: 'undo', t: 'Скасувати', icon: 'arrow.uturn.backward' });
    // Наступна справа
    let n = R.next;
    if (b.id === 'gym') { const ds = R.after.find(x => x.dep === 'dinner' || x.dep === 'lunch'); v.next = { t: 'Додому, душ' + (ds ? ', ' + (ds.dep === 'dinner' ? 'вечеря' : 'обід') : ''), at: '' }; }
    else if (b.steps && v.step < b.steps.length - 1) v.next = { t: b.steps[v.step + 1].t, at: hm(b.steps[v.step + 1].s) };
    else if (n) v.next = { t: n.steps ? n.steps[0].t : n.title, at: hm(n.s) };
    else { const a = wakeFor(db, addDays(key, 1)); v.next = { t: 'Підйом', at: hm(a.wake) }; }
    if (v.next && n && n.steps && !b.steps) { v.next.t = n.way === 'out' ? 'Вихід із дому' : 'Дорога додому'; v.next.at = hm(n.way === 'out' ? n.s : n.plan.leave); }
    v.until = Math.max(now + 1, Math.min(1440, edge));
    if (b.id === 'prep' || b.cat === 'wake') { const w = wakeFor(db, b.id === 'prep' ? addDays(key, 1) : key); if (w.short && w.wake === w.base && w.rec < w.wake && b.id === 'prep') v.note = 'Радимо будильник ' + hm(w.rec); }
    v.blocks = D.blocks; v.D = D; v.cur = b;
    return v;
  }

  // Що саме вміщається у Medium: однакове рішення для віджета та попереднього перегляду.
  function face(v) {
    const sd = { Понеділок: 'ПН', Вівторок: 'ВТ', Середа: 'СР', Четвер: 'ЧТ', "П'ятниця": 'ПТ', Субота: 'СБ', Неділя: 'НД' }[v.day], dt = v.date.toUpperCase();
    const f = { big: v.big, icon: v.icon, title: v.title, sub: v.sub, items: v.items, timer: v.timer, actions: v.actions, next: v.next, num: ['am', 'pm'].includes(v.cur.group) && v.cat !== 'meal' };
    f.head = (v.big ? v.day.toUpperCase() : sd) + ' ' + dt + ' · ' + v.label.toUpperCase(); f.right = v.big ? '' : v.time; f.time = v.big ? v.time : '';
    if (v.note && v.note !== 'За плановим розкладом') f.sub = f.sub && !v.big ? f.sub + ' · ' + v.note : v.big ? (f.sub ? f.sub + ' · ' : '') + v.note : v.note;
    if (f.items.length >= 4) f.sub = v.cat === 'meal' || !v.note ? '' : v.note; if (f.items.length >= 4 && f.sub) f.items = f.items.slice(0, 3);
    if (v.id === 'spanish') f.next = null;
    return f;
  }

  // ---------- дії ----------
  function act(db, date, a) {
    const key = keyOf(date), now = minOf(date), before = clone(db.state.days[key] || {}), d = dayW(db, key), S = d.b, x = id => S[id] || (S[id] = {});
    const undoTask = a.id === 'task' ? a.arg : null;
    let msg = '';
    if (a.id === 'undo') { const u = db.state.undo; if (u) { if (Object.keys(u.day).length) db.state.days[u.key] = u.day; else delete db.state.days[u.key]; if (u.task) { const t = db.state.tasks.find(q => q.id === u.task); if (t) t.done = null; } db.state.undo = null; } return 'Скасовано'; }
    const set = (id, st) => { Object.assign(x(id), { st, at: now }); };
    switch (a.id) {
      case 'done': set(a.arg, 'done'); msg = 'Виконано'; break;
      case 'finish': set(a.arg, 'done'); msg = 'Завершено о ' + hm(now); break;
      case 'skip': set(a.arg, 'skipped'); msg = 'Пропущено'; break;
      case 'cancel': set(a.arg, 'cancelled'); msg = 'Скасовано'; break;
      case 'reopen': delete S[a.arg]; msg = 'Повернуто'; break;
      case 'snooze': { const b = resolve(db, key, now).D.blocks.find(q => q.id === a.arg); const q = x(a.arg); q.shift = (q.shift || 0) + (b && b.s < now ? now - b.s : 0) + (a.n || 10); delete q.st; msg = 'Відкладено на ' + (a.n || 10) + ' хв'; break; }
      case 'move': { const b = resolve(db, key, now).D.blocks.find(q => q.id === a.arg), q = x(a.arg); if (b && a.to != null) { q.shift = (q.shift || 0) + (a.to - b.s); delete q.st; msg = 'Перенесено на ' + hm(a.to); } break; }
      case 'extend': { const q = x(a.arg); q.ext = (q.ext || 0) + (a.n || 30); msg = 'Продовжено'; break; }
      case 'step': { const q = x(a.arg); q.step = (q.step || 0) + 1; msg = 'Етап готовий'; break; }
      case 'leg': {
        const v = view(db, date), b = v.cur, way = a.arg; if (!b.steps || b.way !== way) { msg = 'Зараз немає поїздки'; break; }
        const i = v.step; if (i >= b.steps.length - 1) { set(way, 'done'); msg = way === 'out' ? 'Ти на місці' : 'Ти вдома'; } else { d.legs = d.legs || {}; d.legs[way] = { i: i + 1, at: now }; msg = 'Далі: ' + b.steps[i + 1].t; } break;
      }
      case 'missed': {
        // Пропущений автобус: перерахунок від поточної хвилини.
        const way = a.arg || (lessons(db, key) && now >= lessons(db, key).s ? 'ret' : 'out'), b = buildDay(db, key, now).blocks.find(q => q.way === way); if (!b) { msg = 'Сьогодні без автобусів'; break; }
        // Який саме автобус: явний вибір користувача або останній підтверджений крок.
        const conf = (d.legs || {})[way], k = b.steps[stepAt(b.steps, now, conf)].k, q0 = b.plan, boarded = conf && conf.i >= (way === 'out' ? 2 : 3);
        const second = a.which ? a.which === (way === 'out' ? 'metro' : 'cityBus') : boarded || (way === 'out' ? k === 'ride2' || k === 'walk2' || q0.how !== 'bus' : k === 'wait2' || k === 'ride2' || k === 'walk2');
        const gone = way === 'out' ? (second ? q0.pass : q0.bus ? q0.bus[0] : now) : second ? (q0.bus ? q0.bus[0] : now) : q0.metro ? q0.metro.dep : now;
        d[way] = { nb: Math.max(now, gone <= now + 15 ? gone : now) + 1, at: second ? 'transfer' : 'stop' }; d.legs = d.legs || {}; delete d.legs[way]; delete S[way];
        const p = way === 'out' ? planOut(db, key, d.out) : planRet(db, key, d.ret);
        msg = !p ? 'Наступного рейсу немає: відкрий маршрут' : way === 'out' ? p.metro.line + ' о ' + hm(p.metro.dep) + (p.late ? ', запізнення ≈ ' + dur(p.late) : ', встигаєш') : 'Вдома ≈ ' + hm(p.home); break;
      }
      case 'late': { d.woke = now; const base = planOut(db, key); d.out = base && now + 12 > base.leave ? { nb: now + 12, at: 'home' } : undefined; const p = planOut(db, key, d.out); msg = p ? 'Вихід о ' + hm(p.leave) + (p.late ? ', запізнення ≈ ' + dur(p.late) : '') : 'Перераховано'; break; }
      case 'awake': if (d.woke == null && now >= 180 && now < 900) { d.woke = now; msg = 'Ранок почався'; } break;
      case 'flag': d.flags[a.arg] = !d.flags[a.arg]; if (!d.flags[a.arg]) delete d.flags[a.arg]; msg = FLAGS[a.arg] + (d.flags[a.arg] ? ': увімкнено' : ': вимкнено'); break;
      case 'clear': delete db.state.days[key]; msg = 'День повернуто до основного графіка'; break;
      case 'task': { const t = (db.state.tasks || []).find(q => q.id === a.arg); if (t) t.done = date.toISOString(); msg = 'Виконано'; break; }
      case 'swap': d.swap = d.swap || {}; if (a.text) d.swap[a.arg] = a.text; else delete d.swap[a.arg]; msg = 'Прийом їжі змінено'; break;
      default: return '';
    }
    db.state.undo = { key, min: now, day: before, task: undoTask };
    return msg;
  }

  // ---------- сповіщення ----------
  function notifications(db, date, days, max) {
    const N = db.cfg.notify, out = []; if (!N.on) return out; const t0 = date.getTime();
    for (let n = 0; n < (days || 5); n++) {
      const key = addDays(keyOf(date), n), D = buildDay(db, key, n ? -1 : minOf(date)), d = dayS(db, key), gy = D.blocks.find(b => b.id === 'gym' && !isClosed(b)), P = D.out, Rr = D.ret;
      const quiet = t => D.blocks.some(b => (b.id === 'gym' || b.id === 'spanish' || b.lesson != null) && !isClosed(b) && t > b.s && t < (b.planEnd || b.e));
      const push = (cat, id, min, title, body, x) => { if (N.cats[cat] === false) return; if (!(x && x.force) && quiet(min)) return; const at = dateAt(key, min); if (at.getTime() <= t0 + 5000) return; out.push(Object.assign({ id: 'daily.' + key + '.' + id, at, title, body: body || '', cat, block: (x && x.block) || '' })); };
      const has = id => D.blocks.find(b => b.id === id && !isClosed(b));
      const ap = alarmPlan(db, key);
      if (ap.wake != null && d.woke == null) push('wake', 'wake', D.wakeAt + 3, 'Час прокидатися', 'Резервне нагадування, якщо будильник не спрацював', { block: 'wake', force: true });
      const o = has('out'), r = has('ret');
      if (o && !((d.legs || {}).out)) { push('leave', 'leave1', o.s - N.leadLeave, 'Вихід через ' + N.leadLeave + ' хв', P ? P.how === 'bus' ? '⟨bus⟩ о ' + hm(P.bus[0]) + ', потім ⟨metro⟩ ' + P.metro.line : 'Пішки до автовокзалу, ⟨metro⟩ ' + P.metro.line + ' о ' + hm(P.metro.dep) : 'Автомобілем'); push('leave', 'leave', o.s, 'Час виходити', P && P.bus ? 'До зупинки ' + db.cfg.transport.walkStop + ' хв, ⟨bus⟩ о ' + hm(P.bus[0]) : ''); }
      if (o && P && P.bus) push('bus', 'bus', P.bus[0] - N.leadBus, 'Скоро ⟨bus⟩', 'Планове прибуття ' + hm(P.bus[0]));
      if (o && P) push('bus', 'alight', P.metro.arr - 4, 'Скоро виходити', P.metro.alight + ', орієнтовно ' + hm(P.metro.arr));
      if (r && Rr && Rr.metro) { push('bus', 'ret', Rr.leave, 'Виходь із корпусу', '⟨metro⟩ ' + Rr.metro.line + ' о ' + hm(Rr.metro.dep), { force: true }); push('bus', 'retx', Rr.metro.arr - 9, 'Скоро виходити', db.cfg.transport.ret.alight, { force: true }); }
      const L = lessons(db, key); if (L && o) push('lesson', 'lesson', L.s - N.leadLesson, 'Перший урок о ' + hm(L.s), L.list[0] ? L.list[0].name : '');
      D.blocks.filter(b => b.cat === 'meal' && b.group !== 'am' && !isClosed(b)).forEach(b => push('meal', b.id, b.s, b.title, b.items.slice(0, 2).join('\n'), { block: b.id }));
      if (gy) push('gym', 'gym', has('gym-go') ? gy.s - db.cfg.gym.walkMin - N.leadGym : gy.s - N.leadGym, gy.title + ' о ' + hm(gy.s), 'Візьми: ' + db.cfg.gym.items.join(', ').toLowerCase());
      const sp = has('spanish'); if (sp) push('spanish', 'spanish', sp.s - N.leadSpanish, 'Іспанська о ' + hm(sp.s), db.cfg.spanish.items.slice(1).join(', '));
      const sh = has('shopping'); if (sh) push('shopping', 'shopping', sh.s, 'Закупівля продуктів', sh.sub);
      const mp = has('mealprep'); if (mp) push('prep', 'mealprep', mp.s, 'Meal Prep', mp.items[0]);
      [['prep', 'prep'], ['hyg-pm', 'care'], ['presleep', 'sleep']].forEach(([id, c]) => { const b = has(id); if (b) push(c, id, b.s, b.title, b.items.slice(0, 4).join('\n'), { block: id }); });
      D.blocks.filter(b => b.cat === 'custom' && !isClosed(b)).forEach(b => push('lesson', b.id, b.s - 15, b.title + ' о ' + hm(b.s), b.sub));
    }
    (db.state.tasks || []).filter(t => !t.done && t.due).forEach(t => { const at = dateAt(addDays(t.due, -1), 20 * 60); if (at > date && at - date < 5 * 864e5 && N.cats.prep !== false) out.push({ id: 'daily.task.' + t.id, at, title: 'Завтра термін: ' + t.title, body: '', cat: 'prep', block: '' }); });
    return out.sort((a, b) => a.at - b.at).slice(0, max || 55);
  }

  // ---------- покупки ----------
  function shopList(db, key) {
    const M = db.cfg.meals, acc = {}, s = db.state.shop;
    const put = (x, k) => { if (x[1] == null) { const id = x[0] + '|шт.'; acc[id] = acc[id] || { name: x[0], q: 0, u: 'шт.' }; acc[id].q += 1; } else { const id = x[0] + '|' + x[2]; acc[id] = acc[id] || { name: x[0], q: 0, u: x[2] }; acc[id].q += +x[1]; } };
    const unknown = new Set();
    Object.values(M.menu).forEach(day => day.forEach(q => { (q.d || []).forEach(id => { const ds = M.dishes[id]; if (!ds) return; if (!ds.ing.length) unknown.add(ds.name); ds.ing.forEach(put); }); (q.f || []).forEach(put); }));
    const list = Object.keys(acc).map(id => { const a = acc[id], q = s.need[id] != null ? s.need[id] : a.q; return { id, name: a.name, q, u: a.u, have: !!s.have[id], bought: !!s.bought[id] }; })
      .concat((s.extra || []).map(a => ({ id: 'x' + a.id, name: a.name, q: a.q || '', u: a.u || '', have: !!s.have['x' + a.id], bought: !!s.bought['x' + a.id], extra: a.id })));
    list.forEach(a => { a.text = a.name + (a.q ? ' ' + (a.u === 'г' && a.q >= 1000 ? String(Math.round(a.q / 10) / 100).replace('.', ',') + ' кг' : a.u === 'мл' && a.q >= 1000 ? String(a.q / 1000).replace('.', ',') + ' л' : a.q + ' ' + a.u) : ''); });
    list.unknown = [...unknown]; return list;
  }

  // ---------- імпорт тексту ----------
  function parseLessons(text) {
    const res = {}, names = [['понеділ', 'lunes', 'dilluns'], ['вівтор', 'martes', 'dimarts'], ['серед', 'miércoles', 'miercoles', 'dimecres'], ['четвер', 'jueves', 'dijous'], ["п'ятниц", 'пʼятниц', 'viernes', 'divendres']]; let cur = null, pend = null;
    String(text).split(/\r?\n/).forEach(raw => {
      const l = raw.trim(); if (!l) return; const low = l.toLowerCase(), di = names.findIndex(a => a.some(n => low.startsWith(n)));
      if (di >= 0) { cur = di + 1; pend = null; return; } if (!cur) return;
      const t = l.match(/(\d{1,2})[:.](\d{2})\s*(?:[-–—aа]|\s)\s*(\d{1,2})[:.](\d{2})/);
      if (t) { const nm = l.replace(t[0], '').replace(/^[\s:·|-]+|[\s:·|-]+$/g, ''), row = { s: p2(t[1]) + ':' + t[2], e: p2(t[3]) + ':' + t[4], name: nm, ok: false }; if (nm) { (res[cur] = res[cur] || []).push(row); pend = null; } else pend = row; }
      else if (pend) { pend.name = l; (res[cur] = res[cur] || []).push(pend); pend = null; }
    });
    return res;
  }
  function parseIng(text) {
    return String(text).split(/\r?\n/).map(l => { l = l.replace(/^[\s•\-–—*]+/, '').replace(/[.;]\s*$/, '').trim(); if (!l) return null; const t = l.match(/^(.*?)[\s:–—-]+(\d+(?:[.,]\d+)?)\s*(г|гр|кг|мл|л|шт\.?|ч\.?\s?л\.?|ст\.?\s?л\.?)$/i); if (!t) return [l, null, '']; let q = +t[2].replace(',', '.'), u = t[3].toLowerCase(); if (u === 'гр') u = 'г'; if (u === 'кг') { q *= 1000; u = 'г'; } if (u === 'л') { q *= 1000; u = 'мл'; } if (u === 'шт') u = 'шт.'; return [t[1].trim(), q, u]; }).filter(Boolean);
  }

  // ---------- резервна копія ----------
  function importJSON(defaults, db, text) {
    let j; try { j = typeof text === 'string' ? JSON.parse(text) : text; } catch (e) { return { err: 'Це не JSON: ' + e.message }; }
    if (!isObj(j)) return { err: 'Очікується обʼєкт JSON' };
    if (j.type === 'daily.cityBus') { if (!isObj(j.sets) || !isObj(j.dates)) return { err: 'Пошкоджений розклад ⟨busco⟩' }; for (const k in j.dates) if (!j.sets[j.dates[k]] || !Array.isArray(j.sets[j.dates[k]].outCity)) return { err: 'Розклад ⟨busco⟩ неповний: ' + k }; const c = Object.assign({}, db, { cfg: Object.assign({}, db.cfg, { cityBus: j }) }); return { db: c, msg: 'Розклад ⟨busco⟩ оновлено до ' + j.validTo }; }
    if (j.type === 'daily.backup') { const n = open(defaults, j); try { view(n, new Date()); notifications(n, new Date(), 7); } catch (e) { return { err: 'Копія не проходить перевірку: ' + e.message }; } return { db: n, msg: 'Копію відновлено' }; }
    if (isObj(j.meals) || isObj(j.college) || isObj(j.care) || isObj(j.transport)) { const n = { cfg: merge(db.cfg, j), state: db.state }; try { view(n, new Date()); notifications(n, new Date(), 7); } catch (e) { return { err: 'Дані не проходять перевірку: ' + e.message }; } return { db: n, msg: 'Розділ оновлено' }; }
    return { err: 'Невідомий тип файла' };
  }

  return { DAYS, MON, CAT, STATUS, FLAGS, m, hm, dur, keyOf, dateAt, minOf, addDays, dowOf, clone, merge, diff, open, pack, newState, dayInfo, session, lessons, planOut, planRet, cityFor, stepAt, mealInfo, ingText, careList, wakeFor, alarmPlan, buildDay, resolve, view, face, act, notifications, shopList, parseLessons, parseIng, importJSON, openTasks, shortDate, isClosed, dayW, evOn, bedFor };
}
