// Daily 2.0: міст між рушієм розкладу (engine.js) і Swift.
// Кожна функція приймає прості значення або JSON-рядки й повертає JSON-рядок.
var N = (function () {
  'use strict';
  var E = DailyEngine(), DEF = null, db = null;
  // Назви ліній і місць у текстах рушія записані мітками ⟨bus⟩, ⟨metro⟩...: значення беруться з transport.names.
  var TOK = { bus: 'автобус', metro: 'приміський автобус', dest: 'коледжу', station: 'автовокзал', cityIn: 'місті', busco: 'автобуса' };
  var J = function (x) {
    var s = JSON.stringify(x); if (s === undefined || s.indexOf('\u27E8') < 0) return s;
    var nm = (db && db.cfg && db.cfg.transport && db.cfg.transport.names) || {};
    return s.replace(/\u27E8(\w+)\u27E9/g, function (m, k) { var v = nm[k] != null ? String(nm[k]) : (TOK[k] || ''); return JSON.stringify(v).slice(1, -1); });
  };
  var CAT = function (c) { return E.CAT[c] || E.CAT.custom; };
  var SKIP = ['night', 'sleep', 'before', 'work-in'];
  // У статистику не входять вільний час, дрібні побутові кроки, непідтверджені та скасовані справи.
  var countable = function (b) { return !b.gap && !b.brk && !b.pend && !b.soft && !b.ask && b.st !== 'cancelled' && SKIP.indexOf(b.id) < 0 && b.cat !== 'free'; };
  var doneish = function (b) { return b.st === 'done'; };
  var missed = function (b) { return b.st === 'skipped'; };
  var ms = function (key, min) { return E.dateAt(key, min).getTime(); };
  var todayKey = function (t) { return E.keyOf(new Date(t)); };
  var nowFor = function (key, t) { var k = todayKey(t); return key === k ? E.minOf(new Date(t)) : key < k ? 1440 : -1; };

  function step(s, key) { return { k: s.k, s: s.s, e: s.e, sMs: ms(key, s.s), eMs: ms(key, s.e), t: s.t, sub: s.sub || '', items: s.items || [], ok: s.ok || '' }; }
  function blk(b, key, all) {
    var c = CAT(b.cat);
    return {
      id: b.id, cat: b.cat, icon: c[1], label: c[0], title: b.title, sub: b.sub || '', s: b.s, e: b.e, sMs: ms(key, b.s), eMs: ms(key, Math.max(b.s, b.e)),
      st: b.st || 'planned', type: b.type, items: b.items || [], gap: !!b.gap, over: !!b.over, group: b.group || '', lesson: b.lesson != null ? b.lesson : -1,
      brk: !!b.brk, way: b.way || '', steps: (b.steps || []).map(function (s) { return step(s, key); }), counted: countable(b), meal: b.meal ? b.meal.id : '',
      planEnd: b.planEnd != null ? b.planEnd : -1, moved: !!b.moved, big: !!b.big, ask: !!b.ask, pend: !!b.pend, soft: !!b.soft, card: b.card || '', hint: b.hint || '', pause: b.pause || '', own: !!b.own, dishes: dishesFor(b, all || [b])
    };
  }
  function prog(D) {
    var c = D.blocks.filter(countable), d = c.filter(doneish).length, m = c.filter(missed).length;
    return { total: c.length, done: d, missed: m, left: c.length - d - m, pct: c.length ? Math.round(d * 100 / c.length) : 0 };
  }
  function plan(p, key) {
    if (!p) return null;
    return {
      how: p.how || '', leaveMs: ms(key, p.leave), bus: p.bus ? [ms(key, p.bus[0]), ms(key, p.bus[1])] : [], metroLine: p.metro ? p.metro.line : '',
      metroDepMs: p.metro ? ms(key, p.metro.dep) : 0, metroArrMs: p.metro ? ms(key, p.metro.arr) : 0, alight: p.metro ? p.metro.alight || '' : '',
      arriveMs: p.arrive != null ? ms(key, p.arrive) : 0, homeMs: p.home != null ? ms(key, p.home) : 0, tight: !!p.tight, late: p.late || 0, stale: !!p.stale, user: !!p.user, walk: p.walk || 0
    };
  }
  function offName(key) { var o = (db.cfg.calendar.off || []).find(function (x) { return key >= x.from && key <= x.to; }); return o ? o.name : ''; }
  function info(key) { var i = E.dayInfo(db, key), T = E.tplAt(db, key); return { tpl: T ? T.name || 'Шаблон' : '', key: key, dow: i.dow, kind: i.kind, label: i.label, college: i.college, work: i.work, offDay: i.offDay, weekend: i.weekend, offName: offName(key), flags: Object.keys(i.flags).filter(function (k) { return i.flags[k]; }) }; }

  function init(defJSON, savedJSON) {
    DEF = JSON.parse(defJSON); var s = null, err = '';
    try { s = savedJSON ? JSON.parse(savedJSON) : null; } catch (e) { err = 'Збережені дані пошкоджені'; s = null; }
    if (s && s.type !== 'daily.backup') s = null;
    db = E.open(DEF, s); db.state.hist = db.state.hist || {};
    try { validate(db); } catch (e) { db = E.open(DEF, null); db.state.hist = {}; err = 'Збережені дані не пройшли перевірку: ' + e.message; }
    return J({ ok: !err, err: err });
  }
  function pack() { return J(E.pack(DEF, db)); }

  function upcoming(D, now, cur, n) {
    return D.blocks.filter(function (b) { return !b.gap && !b.pend && !E.isClosed(b) && b.s > now && b !== cur && SKIP.indexOf(b.id) < 0 && !b.brk; }).slice(0, n || 4);
  }
  function viewAt(t) {
    var date = new Date(t), v = E.view(db, date), key = v.key, now = v.now, D = v.D, f = E.face(v);
    var nx = v.next && v.D.blocks.find(function (b) { return !b.gap && !b.pend && !E.isClosed(b) && b.s > now && b !== v.cur; });
    var nextMs = nx ? ms(key, nx.steps && nx.way === 'ret' && nx.plan ? nx.plan.leave : nx.s) : ms(E.addDays(key, 1), E.wakeFor(db, E.addDays(key, 1)).wake);
    return {
      key: key, at: t, day: v.day, date: v.date, id: v.id, cat: v.cat, icon: v.icon, label: v.label, head: f.head, time: v.time, title: v.title, sub: v.sub || '',
      items: v.items || [], big: !!v.big, note: v.note || '', mode: v.mode || '',
      actions: (v.actions || []).filter(function (a) { return !a.url; }).map(function (a) { return { id: a.id, arg: a.arg || '', n: a.n || 0, t: a.t, icon: a.icon || 'checkmark', main: !!a.main }; }),
      link: (v.actions || []).filter(function (a) { return a.url; }).map(function (a) { return a.url; })[0] || '',
      next: v.next ? { t: v.next.t, at: v.next.at || '' } : null, nextMs: nextMs,
      curStartMs: ms(key, v.cur.s), curEndMs: ms(key, Math.max(v.cur.s, Math.min(v.cur.e, 1440))), timerMs: v.timer != null ? ms(key, v.timer) : 0,
      untilMs: ms(key, v.until), step: v.step != null ? v.step : -1, steps: v.cur.steps ? v.cur.steps.length : 0,
      up: upcoming(D, now, v.cur, 6).map(function (b) { return blk(b, key, D.blocks); }), progress: prog(D), warn: D.warn || [], cd: v.cd || '', cdMs: v.cdAt != null ? ms(key, v.cdAt) : 0,
      leaveT: v.leave ? v.leave.t : '', leaveMs: v.leave ? ms(key, v.leave.min) : 0, leaveSoon: !!(v.leave && v.leave.soon), free: !!v.cur.gap && v.cat === 'free', ask: !!v.cur.ask, counted: countable(v.cur), edgeMs: edgeMs(v, key, now)
    };
  }
  // Найближча мить, коли на екрані щось зміниться: межа будь-якої справи дня. До неї перераховувати нічого.
  function edgeMs(v, key, now) {
    var x = v.until; v.D.blocks.forEach(function (b) { if (b.s > now && b.s < x) x = b.s; if (b.e > now && b.e < x) x = b.e; }); return ms(key, x);
  }
  // Відбиток того, що бачить віджет сьогодні й у наступні два дні: без зміни відбитка перезавантажувати його не треба.
  function sig(t) {
    var k = todayKey(t), a = [db.cfg.app, db.state.undo ? db.state.undo.min : 0], h = 2166136261;
    for (var i = 0; i < 3; i++) { var q = E.addDays(k, i); a.push(E.buildDay(db, q, nowFor(q, t)).blocks.map(function (b) { return [b.id, b.s, b.e, b.st, b.title, b.sub, b.ask ? 1 : 0, b.items]; })); }
    var s = JSON.stringify(a); for (var j = 0; j < s.length; j++) h = Math.imul(h ^ s.charCodeAt(j), 16777619); return J({ sig: s.length + '.' + (h >>> 0) });
  }
  // До якого дня заплановано все й до якого — лише важливе (виходи, заняття, питання).
  function horizon(t, days, max) {
    var all = E.notifications(db, new Date(t), days, 9999), have = {}, sel = E.notifications(db, new Date(t), days, max), end = E.addDays(todayKey(t), days - 1);
    sel.forEach(function (n) { have[n.id] = 1; });
    var lost = all.filter(function (n) { return !have[n.id]; }), key = lost.filter(function (n) { return n.key; }), before = function (n) { return n ? E.addDays(E.keyOf(n.at), -1) : end; };
    return J({ count: sel.length, total: all.length, all: before(lost[0]), important: before(key[0]), end: end });
  }
  function view(t) { return J(viewAt(t)); }

  // Знімки для віджета: новий запис у момент, коли змінюється поточна справа.
  function timeline(t, count) {
    var out = [], c = t, end = t + 26 * 3600e3;
    for (var i = 0; i < (count || 30) && c < end; i++) {
      var v = viewAt(c); out.push(v);
      var nx = Math.max(v.untilMs, c + 60e3); c = Math.floor(nx / 60e3) * 60e3; if (c <= v.at) c = v.at + 60e3;
    }
    return J(out);
  }

  function day(key, t) {
    var D = E.buildDay(db, key, nowFor(key, t));
    var chk = (db.state.days[key] || {}).chk || {};
    return J({ key: key, info: info(key), blocks: D.blocks.map(function (b) { var o = blk(b, key, D.blocks); o.chk = chk[b.id] || []; return o; }), warn: D.warn, progress: prog(D),
      wakeMs: ms(key, D.wakeAt), bedMs: ms(key, D.bed), homeMs: D.home != null ? ms(key, D.home) : 0, out: plan(D.out, key), ret: plan(D.ret, key), asks: (D.asks || []).map(function (a) { return askOut(a, key); }), edit: edit(key, D) });
  }
  function askOut(a, key) { return { key: key, id: a.id, kind: a.kind, title: a.title, text: a.text, s: a.s || '', e: a.e || '' }; }
  // Значення для редактора одного дня: що діє зараз і що змінено саме для цієї дати.
  function edit(key, D) {
    var d = db.state.days[key] || {}, over = d.over || {}, W = E.workFor(db, key), g = E.session(db, key, 'gym'), s = E.session(db, key, 'spanish'), L = E.lessons(db, key), P = E.periodAt(db, key);
    var pair = function (x) { return x ? [E.hm(x.s), E.hm(x.e)] : []; }, S = (d.b || {}).work, fact = d.fact || {}, br = Object.assign({}, W ? W.p.breaks : {}, over.breaks);
    var changed = Object.keys(over); if (d.wake) changed.push('wake'); if (d.homeAt) changed.push('home'); if (d.fact) changed.push('fact'); if (d.conf) changed.push('conf'); changed = changed.concat(Object.keys(d.flags || {}));
    return { wake: E.hm(D.wake.wake), bed: E.hm(D.bed), leave: W ? E.hm(W.leave) : D.out ? E.hm(D.out.leave) : '', home: D.home != null ? E.hm(D.home) : '', gym: pair(g), spanish: pair(s), work: pair(W), college: pair(L),
      period: P ? P.name : '', planned: !!P && E.workPlanned(db, key, P), extra: !!(W && W.extra), done: !!(fact.e || (S && S.st === 'done')), factS: fact.s || (W ? E.hm(W.s) : ''), factE: fact.e || (S && S.st === 'done' ? E.hm(S.at) : W ? E.hm(W.e) : ''),
      lead: D.lead, short: E.shortFor(db, key), diffs: diffs(key),
      breakSnack: br.snack1 || '', breakLunch: br.lunch || '', changed: changed };
  }
  // Ручні правки дати, які з'явилися раніше за шаблон: показуємо обидва варіанти, вибирає користувач.
  function diffs(key) {
    var d = db.state.days[key] || {}, T = E.tplAt(db, key), dow = E.dowOf(key), out = []; if (!d.old || !T) return out;
    var pr = function (x) { return x ? x[0] + '–' + x[1] : 'немає'; }, o = d.over || {};
    if (d.old.wake && d.wake) out.push({ id: 'wake', title: 'Підйом', mine: d.wake, plan: E.byDow(T.wake, dow) || '' });
    if (d.old.bed && o.bed) out.push({ id: 'bed', title: 'Сон', mine: o.bed, plan: E.byDow(T.bed, dow) || '' });
    [['gym', 'Тренування'], ['spanish', 'Іспанська']].forEach(function (x) { if (d.old[x[0]] && o[x[0]]) out.push({ id: x[0], title: x[1], mine: pr(o[x[0]]), plan: pr((T[x[0]] || {})[dow]) }); });
    return out;
  }
  function markOld(n, from, to) { Object.keys(n.state.days || {}).forEach(function (k) { if (k < from || k > to) return; var d = n.state.days[k], o = d.over || {}, m = {}; if (d.wake) m.wake = true; ['bed', 'gym', 'spanish'].forEach(function (x) { if (o[x]) m[x] = true; }); if (Object.keys(m).length) d.old = m; }); }
  function settle(key, id, keep) {
    var d = E.dayW(db, key); if (!keep) { if (id === 'wake') delete d.wake; else if (d.over) delete d.over[id]; }
    if (d.old) { delete d.old[id]; if (!Object.keys(d.old).length) delete d.old; } return J({ ok: true, msg: keep ? 'Залишено твій запис' : 'Застосовано план' });
  }

  // ---------- режим і найближча зміна ----------
  function modeAt(key) {
    var o = E.offAt(db, key), P = E.periodAt(db, key), c = db.cfg.calendar, T = E.tplAt(db, key);
    if (o && o.kind === 'vacation') return { id: 'off:' + o.from, kind: 'vacation', name: o.name, from: o.from, to: o.to, tpl: T ? T.name || '' : '' };
    if (P) return { id: 'work:' + P.id, kind: 'work', name: P.name, from: P.from, to: P.to, tpl: '' };
    if (key >= c.start && key <= c.end && Object.keys(db.cfg.college.hours || {}).some(function (k) { return db.cfg.college.hours[k]; })) return { id: 'college', kind: 'college', name: 'Навчання', from: c.start, to: c.end, tpl: '' };
    return { id: 'free', kind: 'free', name: 'Звичайний тиждень', from: '', to: '', tpl: '' };
  }
  function mode(t) {
    var k = todayKey(t), m = modeAt(k), x = [], add = function (q) { if (q && q > k) x.push(q); };
    (db.cfg.calendar.off || []).forEach(function (o) { if (o.kind === 'vacation') { add(o.from); add(E.addDays(o.to, 1)); } });
    E.workPeriods(db).forEach(function (p) { add(p.from); add(E.addDays(p.to, 1)); add(p.back); }); add(db.cfg.calendar.start); add(E.addDays(db.cfg.calendar.end, 1));
    x.sort(); var nk = x.find(function (q) { return modeAt(q).id !== m.id; }) || '';
    // Кінець навчального відрізка — день перед наступною зміною режиму.
    if (m.kind === 'college' && nk) m.to = E.addDays(nk, -1);
    var n = nk ? modeAt(nk) : null; return J(Object.assign({}, m, { nextKey: nk, next: n ? n.name : '', nextKind: n ? n.kind : '', wake: nk ? E.hm(E.wakeFor(db, nk).wake) : '' }));
  }

  // ---------- підйом і сон ----------
  var WD = ['Кожна неділя', 'Кожен понеділок', 'Кожен вівторок', 'Кожна середа', 'Кожен четвер', 'Кожна п’ятниця', 'Кожна субота'];
  function why(src, key) {
    var T = E.tplAt(db, key), P = E.periodAt(db, key), dow = E.dowOf(key);
    return src === 'date' ? 'Змінено лише для цієї дати' : src === 'template' ? (T ? T.range.name + ' · шаблон «' + (T.name || '') + '»' : '') : src === 'period' ? (P ? P.name : 'Практика') + ': за часом виходу' : src === 'off' ? 'Вихідний без шаблону канікул' : 'Звичайний тиждень, ' + E.DAYS[dow].toLowerCase();
  }
  function sleep(key) {
    var nx = E.addDays(key, 1), w = E.wakeFor(db, key), n = E.wakeFor(db, nx), b = E.bedInfo(db, key), bed = E.bedFor(db, key), T = E.tplAt(db, key), W = E.workFor(db, key), D = E.buildDay(db, key, -1), a = E.alarmPlan(db, key), an = E.alarmPlan(db, nx), d = db.state.days[key] || {}, o = d.over || {};
    // Для області «Ці канікули» — останні години періоду, а не ті, з якими минає вибраний день.
    var dow = E.dowOf(key), R = T ? E.tplWith(db, T.id, ((db.cfg.offPlan || {})[T.range.from] || {}).set) : null;
    // Нагадування мовчить з однієї з трьох причин: сповіщення вимкнено, цей вид вимкнено, у вихідні будні його не просили.
    var A = db.cfg.notify || {}, off = !A.on ? 'all' : (A.cats || {}).wake === false ? 'cat' : a.wake == null ? 'off' : '';
    var ch = []; if (d.wake) ch.push('wake'); ['bed', 'lead', 'shortEve'].forEach(function (x) { if (o[x] != null) ch.push(x); }); var set = T ? ((db.cfg.offPlan || {})[T.range.from] || {}).set || {} : {};
    return J({ key: key, day: E.DAYS[E.dowOf(key)], mode: E.dayInfo(db, key).label, tpl: T ? T.name || '' : '', range: T ? T.range.name : W ? W.p.name : '', rangeFrom: T ? T.range.from : W ? W.p.from : '', rangeTo: T ? T.range.to : W ? W.p.to : '', canRange: !!(T || W),
      wake: E.hm(w.wake), wakeWhy: why(w.src, key), bed: E.hm(bed), bedWhy: why(b.src, key), lead: D.lead, eve: E.hm(Math.min(1440, bed) - D.lead), short: E.shortFor(db, key), nextWake: E.hm(n.wake), nextWhy: why(n.src, nx),
      sleepMin: Math.round((ms(nx, n.wake) - ms(key, bed)) / 60000), remind: !off, nextRemind: an.wake != null && off !== 'all' && off !== 'cat', recommended: w.rec !== w.plan ? E.hm(w.rec) : '', leave: w.leave != null ? E.hm(w.leave) : '', woke: d.woke != null ? E.hm(d.woke) : '',
      changed: ch, rangeChanged: Object.keys(set),
      // Звичайний тиждень: будній вихідний без шаблону має власну годину, спільну для всіх таких днів.
      weekday: /\.off$/.test(sleepPath(key, 'week', 'wake')) ? 'Кожен вихідний серед тижня' : WD[dow], weekWake: get(db.cfg, sleepPath(key, 'week', 'wake')) || E.hm(w.wake), weekBed: get(db.cfg, sleepPath(key, 'week', 'bed')) || E.hm(bed), weekLead: +db.cfg.week.eveningLead || 45,
      remindOff: off, offAlarm: !!w.off && !d.wake, rangeWake: R ? E.byDow(R.wake, dow) || E.hm(w.wake) : E.hm(w.wake), rangeBed: R ? E.byDow(R.bed, dow) || E.hm(bed) : E.hm(bed), rangeLead: R ? +(R.lead || db.cfg.week.eveningLead) || 45 : D.lead, steps: D.blocks.filter(function (x) { return x.group === 'pm'; }).map(function (x) { return { id: x.id, t: x.title, s: E.hm(x.s), e: E.hm(x.e), min: x.e - x.s }; }) });
  }
  // Де лежить значення для вибраної області: дата, цей період або звичайний тиждень.
  function sleepPath(key, scope, field) {
    var T = E.tplAt(db, key), W = E.workFor(db, key), i = E.dayInfo(db, key), dk = T || i.weekend || !i.offDay ? String(i.dow) : 'off';
    if (scope === 'range') return T ? 'offPlan.' + T.range.from + '.set.' + field : W && (field === 'wake' || field === 'bed') ? 'periods.' + W.p.id + '.' + field : '';
    return field === 'lead' ? 'week.eveningLead' : field === 'shortEve' ? 'week.eveningShort' : 'week.' + field + '.' + dk;
  }
  function setSleep(key, scope, field, valueJSON, t) {
    var v = JSON.parse(valueJSON), time = field === 'wake' || field === 'bed';
    if (time && !/^([01]\d|2[0-3]):[0-5]\d$/.test(String(v))) return J({ ok: false, err: 'Перевір час' });
    if (field === 'bed' && E.m(v) >= 360 && E.m(v) < 1080) return J({ ok: false, err: 'Час сну має бути між 18:00 і 05:59' });
    if (field === 'lead' && !(v >= 15 && v <= 180)) return J({ ok: false, err: 'Вечірня підготовка — від 15 до 180 хв' });
    if (field === 'wake' && E.m(v) > E.bedFor(db, key) - E.leadFor(db, key) - 60) return J({ ok: false, err: 'Підйом має бути раніше за вечірню підготовку' });
    if (scope === 'date') { var d = E.dayW(db, key); if (field === 'wake') d.wake = v; else { d.over = d.over || {}; if (field === 'shortEve' && !!v === !!db.cfg.week.eveningShort) delete d.over.shortEve; else d.over[field] = v; } return J({ ok: true }); }
    var T = scope === 'range' ? E.tplAt(db, key) : null; if (T && field === 'shortEve') return J({ ok: false, err: 'Скорочена рутина діє для дати або звичайного тижня' });
    if (T) return applyRange(t || Date.now(), T.range.from, field, function (set) { if (J0(T.plan[field]) === J0(v)) delete set[field]; else set[field] = v; });
    var p = sleepPath(key, scope, field); return p ? setPath(p, valueJSON) : J({ ok: false, err: 'Для цього дня немає окремого періоду' });
  }
  // Перегляд перед скиданням: що було, що стане й чи є що скидати. do_ = true — скинути лише цю годину.
  function resetSleep(key, scope, field, do_, t) {
    var at = key, show = function () { var x = JSON.parse(sleep(at)), k = scope === 'week'; return field === 'wake' ? (k ? x.weekWake : x.wake) : field === 'bed' ? (k ? x.weekBed : x.bed) : field === 'lead' ? (k ? x.weekLead : x.lead) + ' хв' : (k ? db.cfg.week.eveningShort : x.short) ? 'скорочена' : 'повна'; };
    var T = scope === 'range' ? E.tplAt(db, key) : null, q = scope === 'date' ? '' : sleepPath(key, scope, field), dd = db.state.days[key] || {};
    // Нічого не змінювали — нічого й перевіряти: екран питає про це під час кожного перемальовування.
    if (scope === 'date' ? (field === 'wake' ? dd.wake : (dd.over || {})[field]) == null : !q || J(get(db.cfg, q)) === J(get(DEF, q))) return J({ ok: true, err: '', any: false, from: '', to: '', msg: '' });
    var c0 = db.cfg, d0 = db.state.days[key] ? E.clone(db.state.days[key]) : null, was = show(), any = false, res = { ok: true };
    if (scope === 'date') { var d = db.state.days[key]; if (d) { if (field === 'wake') { any = d.wake != null; delete d.wake; } else if (d.over) { any = d.over[field] != null; delete d.over[field]; } } }
    else { var a = J(get(db.cfg, q)); res = JSON.parse(T ? resetRange(t || Date.now(), T.range.from, field) : resetPath(q)); any = a !== J(get(db.cfg, q));
      // Для періоду показуємо перший день, який справді зміниться: сьогоднішній міг уже минути.
      if (T && any && res.ok) { var c1 = db.cfg, st = db.state; for (var g = key; g <= T.range.to; g = E.addDays(g, 1)) if (J0(slotAt({ cfg: c0, state: st }, g, field)) !== J0(slotAt({ cfg: c1, state: st }, g, field))) { at = g; break; } db.cfg = c0; was = show(); db.cfg = c1; } }
    var to = show(); if (!do_ || !res.ok) { db.cfg = c0; if (d0) db.state.days[key] = d0; }
    return J({ ok: !!res.ok, err: res.err || '', any: any, from: was, to: to, msg: res.msg || '' });
  }
  function get(o, path) { String(path).split('.').forEach(function (k) { o = o == null ? undefined : o[k]; }); return o === undefined ? null : o; }

  // ---------- канікули й шаблони ----------
  function ranges() {
    return J((db.cfg.calendar.off || []).map(function (o) { var p = (db.cfg.offPlan || {})[o.from] || {}, t = (db.cfg.templates || {})[p.tpl]; return { from: o.from, to: o.to, name: o.name, kind: o.kind || 'vacation', tpl: t ? p.tpl : '', tplName: t ? t.name || p.tpl : '', suggest: o.kind === 'vacation' && !t && (db.cfg.templates || {})[db.cfg.offDefault] ? db.cfg.offDefault : '', changed: Object.keys(p.set || {}).length > 0 }; }));
  }
  // ---------- години всього періоду ----------
  // Зміна діє від дня D: минулі дні лишаються з тими годинами, з якими минули (offPlan[…].was = [{ to, set }]).
  function rangeAt(c, from) { return (c.calendar.off || []).find(function (o) { return o.from === from && (o.kind || 'vacation') === 'vacation'; }) || null; }
  function tidy(set) {
    ['gym', 'spanish'].forEach(function (k) { if (set[k] && !Object.keys(set[k]).length) delete set[k]; });
    if (set.chores) { Object.keys(set.chores).forEach(function (k) { if (!Object.keys(set.chores[k] || {}).length) delete set.chores[k]; }); if (!Object.keys(set.chores).length) delete set.chores; }
  }
  function editRange(c, from, D, change) {
    var p = c.offPlan[from], prev = E.addDays(D, -1), segs = (p.was || []).concat([{ to: '9999-12-31', set: p.set }]).map(function (w) { return { to: w.to, set: E.clone(w.set || {}) }; });
    if (D > from && !segs.some(function (w) { return w.to === prev; })) { var i = segs.findIndex(function (w) { return w.to >= D; }); segs.splice(i, 0, { to: prev, set: E.clone(segs[i].set) }); }
    segs.forEach(function (w) { if (w.to >= D) { change(w.set); tidy(w.set); } });
    var out = []; segs.forEach(function (w) { var l = out[out.length - 1]; if (w.to < from) return; if (l && E.diff(l.set, w.set) === undefined) l.to = w.to; else out.push(w); });
    var cur = out.pop().set; if (Object.keys(cur).length) p.set = cur; else delete p.set; if (out.length) p.was = out; else delete p.was;
  }
  // Години справи цього дня. Порівняння старих і нових показує, чи зачепить зміна те, що вже почалося.
  function slotAt(n, key, what) {
    var T = E.tplAt(n, key), x; if (what === 'wake') return [E.wakeFor(n, key).wake];
    if (what === 'bed' || what === 'lead') return [E.bedFor(n, key) - E.leadFor(n, key), E.bedFor(n, key)];
    if (what === 'gym' || what === 'spanish') { x = E.session(n, key, what); return x ? [x.s, x.e, x.name] : null; }
    x = ((T && T.chores) || n.cfg.chores || {})[what]; return x && x.day === E.dowOf(key) ? [E.m(x.start), E.m(x.end)] : null;
  }
  function applyRange(t, from, what, change) {
    var o = rangeAt(db.cfg, from), p = (db.cfg.offPlan || {})[from], today = todayKey(t), now = E.minOf(new Date(t)), msg = '';
    if (!o || !p || !(db.cfg.templates || {})[p.tpl]) return J({ ok: false, err: 'Період або його шаблон не знайдено' });
    if (o.to < today) return J({ ok: false, err: 'Цей період уже минув, його дні не змінюються' });
    var make = function (D) { var c = E.clone(db.cfg); editRange(c, from, D, change); return { cfg: c, state: db.state }; }, D = today > from ? today : from, n = make(D);
    var a = slotAt(db, D, what), b = slotAt(n, D, what), d = db.state.days[D] || {}, S = d.b || {};
    if (D === today && J0(a) !== J0(b)) {
      var marks = { gym: ['gym', 'gym-prep', 'gym-go'], spanish: ['spanish', 'sp-prep'] }[what] || [what];
      if (Math.min(a ? a[0] : 9999, b ? b[0] : 9999) <= now || (what === 'wake' && d.woke != null) || marks.some(function (id) { return S[id] && (S[id].st || S[id].step || S[id].ext); })) {
        // Сьогодні ця справа вже почалася: решта днів змінюється, а сьогоднішній лишається таким, яким минає.
        D = E.addDays(today, 1); if (D <= o.to) n = make(D);
        var hit = false; for (var q = D; q <= o.to && !hit; q = E.addDays(q, 1)) hit = J0(slotAt(db, q, what)) !== J0(slotAt(n, q, what));
        if (!hit) return J({ ok: false, err: 'Сьогодні вже запізно, а до кінця періоду інших таких днів немає. Сьогоднішній день можна змінити в «Календарі».' });
        msg = 'Діє з ' + E.shortDate(D) + '. Сьогоднішній день не змінено.';
      }
    }
    var r = JSON.parse(setCfg(J0(n.cfg))); if (r.ok) { r.msg = msg; r.id = D; } return J(r);
  }
  var TIME = /^([01]\d|2[0-3]):[0-5]\d$/;
  function badPair(s, e) { return !TIME.test(String(s)) || !TIME.test(String(e)) ? 'Перевір час' : E.m(s) < E.m(e) ? '' : 'Кінець має бути пізніше за початок'; }
  // gym, spanish: { <день>: [початок, кінець, назва] | null }. shopping, mealprep: { day, start, end }, day: -1 — без справи.
  function setRange(t, from, what, json) {
    var v = JSON.parse(json) || {}, T = (db.cfg.templates || {})[((db.cfg.offPlan || {})[from] || {}).tpl] || {}, err = '';
    if (what === 'gym' || what === 'spanish') {
      var keys = Object.keys(v); keys.forEach(function (k) { if (!/^[0-6]$/.test(k)) err = 'Невідомий день'; else if (v[k]) err = err || badPair(v[k][0], v[k][1]); });
      if (err || !keys.length) return J({ ok: false, err: err || 'Нічого не змінено' });
      return applyRange(t, from, what, function (set) {
        var S = set[what] = set[what] || {};
        keys.forEach(function (k) { var base = (T[what] || {})[k] || null, x = v[k] ? [v[k][0], v[k][1]].concat(v[k][2] ? [v[k][2]] : (base || []).slice(2)) : null; if (J0(x) === J0(base)) delete S[k]; else S[k] = x; });
      });
    }
    if (what !== 'shopping' && what !== 'mealprep') return J({ ok: false, err: 'Невідома справа' });
    if (v.day !== -1) { err = !(v.day >= 0 && v.day <= 6) ? 'Невідомий день' : badPair(v.start, v.end); if (err) return J({ ok: false, err: err }); }
    return applyRange(t, from, what, function (set) {
      var base = (T.chores || db.cfg.chores || {})[what] || {}, x = {}; ['day', 'start', 'end'].forEach(function (k) { if (v[k] !== undefined && v[k] !== base[k] && (k === 'day' || v.day !== -1)) x[k] = v[k]; });
      set.chores = set.chores || {}; set.chores[what] = x;
    });
  }
  // Повернути одну справу до шаблону (або до того, що прийшло з файлом даних).
  function resetRange(t, from, what) {
    var p = (db.cfg.offPlan || {})[from] || {}, d = ((DEF || {}).offPlan || {})[from] || {}, base = d.tpl === p.tpl ? d.set || {} : {}, chore = what === 'shopping' || what === 'mealprep';
    return applyRange(t, from, what, function (set) {
      if (!chore) { if (base[what] !== undefined) set[what] = E.clone(base[what]); else delete set[what]; return; }
      var b = (base.chores || {})[what]; set.chores = set.chores || {}; if (b) set.chores[what] = E.clone(b); else delete set.chores[what];
    });
  }
  // Години періоду для редактора: що діє від сьогодні, що змінено проти шаблону, що накладається й які дати змінено окремо.
  function rangePlan(t, from) {
    var o = rangeAt(db.cfg, from), p = (db.cfg.offPlan || {})[from] || {}, B = (db.cfg.templates || {})[p.tpl]; if (!o || !B) return J(null);
    var today = todayKey(t), T = E.tplWith(db, p.tpl, p.set), q = today > o.from && today <= o.to ? today : o.from, days = [], left = {}, own = [];
    for (; q <= o.to; q = E.addDays(q, 1)) { days.push(q); left[E.dowOf(q)] = true; }
    var week = [1, 2, 3, 4, 5, 6, 0].filter(function (w) { return left[w]; }), one = function (v) { return typeof v === 'string' ? v : (v || {}).all || ''; };
    var slots = function (what) {
      var cur = T[what] || {}, base = B[what] || {}, all = [1, 2, 3, 4, 5, 6, 0], pick = function (O) { var k = all.find(function (w) { return O[w]; }); return k == null ? null : O[k]; }, usual = (db.cfg[what] || {}).sessions || {};
      var any = pick(cur) || pick(base), used = all.filter(function (w) { return cur[w]; }).map(function (w) { return cur[w][2]; }), names = all.concat(all).map(function (w, i) { return ((i < 7 ? base : usual)[w] || [])[2]; }).filter(Boolean);
      return week.map(function (w) {
        var x = cur[w], z = x || base[w] || any || usual[w] || pick(usual) || ['12:00', '13:00'], name = what !== 'gym' ? '' : (x || base[w] || [])[2] || names.find(function (n) { return used.indexOf(n) < 0; }) || names[0] || 'Тренування';
        return { dow: w, day: E.DAYS[w], on: !!x, s: z[0], e: z[1], name: name, changed: J0(x || null) !== J0(base[w] || null) };
      });
    };
    var C = db.cfg.chores || {}, CB = B.chores || C, CN = T.chores || C;
    var chores = [['shopping', 'Закупи'], ['mealprep', 'Заготовки']].filter(function (k) { return C[k[0]] || CB[k[0]] || CN[k[0]]; }).map(function (k) {
      var b = CB[k[0]] || { day: -1 }, x = CN[k[0]] || { day: -1 }, z = Object.assign({}, C[k[0]], b, x), on = x.day >= 0;
      return { id: k[0], title: k[1], on: on, day: on ? x.day : b.day >= 0 ? b.day : (C[k[0]] || {}).day >= 0 ? C[k[0]].day : 6, s: z.start || '12:00', e: z.end || '13:00', changed: ['day', 'start', 'end'].some(function (f) { return (x[f] == null ? '' : x[f]) !== (b[f] == null ? '' : b[f]); }) };
    });
    var gym = slots('gym'), spanish = slots('spanish'), walk = (db.cfg.gym || {}).walkMin || 0, warn = [];
    week.forEach(function (w) {
      var L = []; gym.forEach(function (x) { if (x.on && x.dow === w) L.push({ t: 'Тренування', s: E.m(x.s), e: E.m(x.e), pad: walk }); }); spanish.forEach(function (x) { if (x.on && x.dow === w) L.push({ t: 'Іспанська', s: E.m(x.s), e: E.m(x.e), pad: 0 }); });
      chores.forEach(function (x) { if (x.on && x.day === w) L.push({ t: x.title, s: E.m(x.s), e: E.m(x.e), pad: 0 }); }); L.sort(function (a, b) { return a.s - b.s; });
      for (var i = 0; i < L.length; i++) for (var j = i + 1; j < L.length; j++) if (L[j].s - L[j].pad < L[i].e + L[i].pad) warn.push(E.DAYS[w] + ': «' + L[i].t + '» до ' + E.hm(L[i].e) + ' і «' + L[j].t + '» з ' + E.hm(L[j].s) + (L[j].s < L[i].e ? ' накладаються.' : ' — бракує часу на дорогу.'));
    });
    days.forEach(function (k) {
      var d = db.state.days[k]; if (!d) return; var v = d.over || {}, f = d.flags || {}, S = d.b || {}, gone = function (id) { return (S[id] || {}).st === 'cancelled' || (v.at || {})[id] != null; };
      [['gym', v.gym || f.noGym || f.sick || gone('gym')], ['spanish', v.spanish || f.noSpanish || gone('spanish')], ['shopping', gone('shopping')], ['mealprep', gone('mealprep')], ['sleep', d.wake || v.bed]].forEach(function (x) { if (x[1]) own.push({ key: k, what: x[0] }); });
    });
    return J({ from: o.from, to: o.to, name: o.name, tpl: p.tpl, tplName: B.name || p.tpl, past: o.to < today, wake: one(T.wake), bed: one(T.bed), sleepChanged: ['wake', 'bed', 'lead'].some(function (k) { return (p.set || {})[k] !== undefined; }), gym: gym, spanish: spanish, chores: chores, warn: warn, own: own });
  }
  function templates() { return J(Object.keys(db.cfg.templates || {}).map(function (id) { var t = db.cfg.templates[id]; return { id: id, name: t.name || id, wake: typeof t.wake === 'string' ? t.wake : (t.wake || {}).all || '', bed: typeof t.bed === 'string' ? t.bed : (t.bed || {}).all || '', def: db.cfg.offDefault === id }; })); }
  function copyTemplate(id, name) { var c = E.clone(db.cfg), n = 't' + Date.now().toString(36); if (!(c.templates || {})[id]) return J({ ok: false, err: 'Шаблон не знайдено' }); c.templates[n] = E.clone(c.templates[id]); c.templates[n].name = name || c.templates[id].name + ' · копія'; var x = JSON.parse(setCfg(J0(c))); x.id = n; return J(x); }

  // Що треба підтвердити найближчими днями.
  function asks(t, days) {
    var out = [], k = todayKey(t), now = E.minOf(new Date(t));
    for (var i = 0; i < (days || 8); i++) { var key = E.addDays(k, i); E.buildDay(db, key, i ? -1 : now).asks.forEach(function (a) { if (i || !a.e || E.m(a.e) > now) out.push(askOut(a, key)); }); }
    return J(out);
  }
  // Відповідь на питання дня: лише для цієї дати, шаблон не змінюється.
  function answer(key, id, choice, from, to) {
    var d = E.dayW(db, key); d.over = d.over || {}; d.conf = d.conf || {};
    if (choice === 'ok') { d.conf[id] = true; }
    else if (choice === 'time') { if (!(E.m(from) < E.m(to))) return J({ ok: false, err: 'Кінець має бути пізніше за початок' }); d.over[id] = [from, to]; d.conf[id] = true; delete d.flags[id === 'work' ? 'noWork' : 'noSpanish']; }
    else if (choice === 'skip') { d.flags[id === 'work' ? 'noWork' : 'noSpanish'] = true; }
    else { delete d.over[id]; delete d.conf[id]; delete d.flags[id === 'work' ? 'noWork' : 'noSpanish']; }
    return J({ ok: true, msg: choice === 'ok' ? 'Підтверджено' : choice === 'time' ? 'Новий час збережено лише для цього дня' : choice === 'skip' ? 'Пропущено лише цього дня' : 'Повернуто' });
  }

  // Практика: план і фактичні години рахуються окремо. Без відмітки години не зараховуються.
  var MONTHS = ['Січень', 'Лютий', 'Березень', 'Квітень', 'Травень', 'Червень', 'Липень', 'Серпень', 'Вересень', 'Жовтень', 'Листопад', 'Грудень'];
  function shift(key, today) {
    var d = db.state.days[key] || {}, P = E.periodAt(db, key), planned = !!P && E.workPlanned(db, key, P), W = E.workFor(db, key), S = (d.b || {}).work, fact = d.fact || {}, h = ((db.state.hist || {})[key] || {}).w;
    if (!planned && !W && !h) return null;
    var plan = planned ? E.m(P.end) - E.m(P.start) : 0, s = fact.s ? E.m(fact.s) : W ? W.s : 0, e = fact.e ? E.m(fact.e) : S && S.st === 'done' ? S.at : null, act = W && e != null ? Math.max(0, e - s) : 0;
    if (!W && !planned && h) { act = h.a; s = h.s; e = h.e; }
    var x = (db.cfg.confirm || {})[key], ask = !!(W && x && (x.what || []).indexOf('work') >= 0 && !(d.conf || {}).work);
    var st = act > 0 ? 'done' : !W ? 'off' : ask ? 'ask' : key < today ? 'unmarked' : 'planned';
    return { key: key, plan: plan, act: act, s: W || act ? E.hm(s) : '', e: act ? E.hm(e) : W ? E.hm(W.e) : '', st: st, extra: !!(W && W.extra) };
  }
  function work(t, id) {
    var all = E.workPeriods(db), today = todayKey(t), p = id ? all.find(function (x) { return x.id === id; }) : all.find(function (x) { return today <= E.addDays(x.to, 14); }) || all[all.length - 1];
    if (!p) return J(null);
    var rows = [], months = [], sum = { n: 0, min: 0, done: 0, act: 0, extra: 0, off: 0, unmarked: 0 }, next = all[all.indexOf(p) + 1], keys = {};
    for (var k = p.from; k <= p.to; k = E.addDays(k, 1)) keys[k] = 1;
    Object.keys(db.state.days).forEach(function (q) { if (((db.state.days[q] || {}).over || {}).work && q >= p.from && (!next || q < next.from)) keys[q] = 1; });
    Object.keys(keys).sort().forEach(function (q) {
      var r = shift(q, today); if (!r) return; rows.push(r);
      if (r.plan) { sum.n++; sum.min += r.plan; var name = MONTHS[+q.slice(5, 7) - 1], g = months.find(function (x) { return x.name === name; }); if (!g) months.push(g = { name: name, n: 0, min: 0 }); g.n++; g.min += r.plan; }
      if (r.act) { sum.done++; sum.act += r.act; if (r.extra) sum.extra += r.act; } if (r.st === 'off') sum.off++; if (r.st === 'unmarked') sum.unmarked++;
    });
    return J({ id: p.id, name: p.name, official: p.official || '', via: p.via || '', place: p.place || '', from: p.from, to: p.to, back: p.back || '', active: today >= p.from && today <= p.to, over: today > p.to || (today === p.to && !!rows.find(function (r) { return r.key === today && r.act; })),
      planned: sum.n, planMin: sum.min, done: sum.done, actMin: sum.act, extraMin: sum.extra, off: sum.off, unmarked: sum.unmarked, months: months, rows: rows });
  }

  function unsure(key) { var x = (db.cfg.confirm || {})[key], d = db.state.days[key] || {}, f = d.flags || {}; return !!x && (x.what || []).some(function (w) { return !(d.conf || {})[w] && !f[w === 'work' ? 'noWork' : 'noSpanish'] && (w === 'work' ? !!E.workFor(db, key) : !!E.session(db, key, w)); }); }
  function changed(key) { var d = db.state.days[key]; return !!d && !!(d.wake || d.homeAt || (d.over && Object.keys(d.over).length) || (d.flags && Object.keys(d.flags).some(function (k) { return d.flags[k]; }))); }
  function month(y, m0) {
    var out = [], ev = db.cfg.calendar.events || [];
    for (var d = 1; d <= 31; d++) {
      var dt = new Date(Date.UTC(y, m0, d, 12)); if (dt.getUTCMonth() !== m0) break; var key = dt.toISOString().slice(0, 10), i = info(key);
      var sp = E.session(db, key, 'spanish'), gy = E.session(db, key, 'gym'), L = E.lessons(db, key);
      out.push({ key: key, info: i, events: ev.filter(function (x) { return x.date === key; }).map(function (x) { return x.name; }),
        own: (db.state.events || []).filter(function (x) { return E.evOn(x, key); }).map(function (x) { return { id: x.id, name: x.name, s: x.s, e: x.e }; }),
        spanish: sp ? E.hm(sp.s) + '–' + E.hm(sp.e) : '', gym: gy ? gy.name + ' ' + E.hm(gy.s) + '–' + E.hm(gy.e) : '', work: i.work ? E.hm(E.workFor(db, key).s) + '–' + E.hm(E.workFor(db, key).e) : '', ask: unsure(key), changed: changed(key), college: L ? E.hm(L.s) + '–' + E.hm(L.e) : '',
        hist: (db.state.hist || {})[key] || null });
    }
    return J(out);
  }

  // Історія: лише дні, у яких користувач щось відмітив.
  function touched(key) { var d = db.state.days[key]; return !!d && ((d.b && Object.keys(d.b).length) || (d.legs && Object.keys(d.legs).length) || (d.flags && Object.keys(d.flags).some(function (k) { return d.flags[k]; })) || d.woke != null || d.fact); }
  function recordDay(key, t) {
    if (!touched(key)) return;
    var D = E.buildDay(db, key, nowFor(key, t)), i = E.dayInfo(db, key), S = (db.state.days[key] || {}).b || {}, p = prog(D);
    // Historical statistics use only explicit marks, never automatically elapsed blocks.
    var marked = D.blocks.filter(function (b) { return countable(b) && S[b.id]; });
    var complete = marked.filter(function (b) { return S[b.id].st === 'done'; });
    var skipped = marked.filter(function (b) { return S[b.id].st === 'skipped'; });
    p = { total: p.total, done: complete.length, missed: skipped.length, pct: p.total ? Math.round(100 * complete.length / p.total) : 0 };
    var g = D.blocks.find(function (b) { return b.id === 'gym'; }), gym = null;
    if (g) gym = S.gym && S.gym.st === 'done' ? 'done' : S.gym && (S.gym.st === 'skipped' || S.gym.st === 'cancelled') ? 'skip' : 'none';
    else if (E.session(db, key, 'gym') === null && db.cfg.gym.sessions[i.dow] && (i.flags.noGym || i.flags.sick)) gym = 'skip';
    var col = null;
    if (i.kind === 'college' && db.cfg.college.hours[i.dow]) col = i.flags.noCollege || i.flags.sick ? 'absent' : (S.college && S.college.st === 'done') || Object.keys(S).some(function (k) { return /^les\d+$/.test(k) && S[k].st === 'done'; }) ? 'present' : 'unknown';
    var sb = D.blocks.find(function (b) { return b.id === 'spanish' && !b.pend && !b.ask; }), sp = sb ? (S.spanish && S.spanish.st === 'done' ? 'done' : 'none') : null;
    db.state.hist[key] = { sp: sp, t: p.total, d: p.done, m: p.missed, pct: p.pct, gym: gym, col: col, w: workHist(key, t),
      miss: skipped.map(function (b) { return b.title; }).slice(0, 20) };
    var keys = Object.keys(db.state.hist).sort(); while (keys.length > 400) delete db.state.hist[keys.shift()];
  }
  function workHist(key, t) { var r = shift(key, todayKey(t)); return r && r.act ? { p: r.plan, a: r.act, s: E.m(r.s), e: E.m(r.e) } : null; }
  function record(t) { var k = todayKey(t); db.state.hist = db.state.hist || {}; recordDay(E.addDays(k, -1), t); recordDay(k, t); return J({ ok: true }); }

  // День коледжу без жодної відмітки — теж день плану: інакше він зникає зі статистики.
  function colAt(key, h) { if (h) return h.col; var i = E.dayInfo(db, key); return i.kind === 'college' && db.cfg.college.hours[i.dow] ? (i.flags.noCollege || i.flags.sick ? 'absent' : 'unknown') : null; }
  function colOver(key, now) { var L = E.lessons(db, key); return !L || L.e <= now; }

  function stats(fromKey, toKey, t) {
    record(t); var H = db.state.hist || {}, keys = Object.keys(H).sort(), th = (db.cfg.app && db.cfg.app.streakPct) || 75;
    var sel = keys.filter(function (k) { return k >= fromKey && k <= toKey; }), sum = { days: sel.length, total: 0, done: 0, missed: 0 };
    var gym = { planned: 0, done: 0 }, col = { present: 0, absent: 0, unknown: 0 }, miss = {};
    sel.forEach(function (k) { var h = H[k]; sum.total += h.t; sum.done += h.d; sum.missed += h.m; if (h.gym) { gym.planned++; if (h.gym === 'done') gym.done++; } (h.miss || []).forEach(function (x) { miss[x] = (miss[x] || 0) + 1; }); });
    var good = function (k) { return H[k] && H[k].pct >= th; }, best = 0, run = 0, prev = null;
    keys.forEach(function (k) { run = good(k) ? (prev && E.addDays(prev, 1) === k && run ? run + 1 : 1) : 0; if (!good(k)) run = 0; best = Math.max(best, run); prev = k; });
    var cur = 0, k = todayKey(t); if (!good(k)) k = E.addDays(k, -1); while (good(k)) { cur++; k = E.addDays(k, -1); }
    var top = Object.keys(miss).map(function (x) { return { t: x, n: miss[x] }; }).sort(function (a, b) { return b.n - a.n; }).slice(0, 5);
    // План — заняття, час яких уже минув, від першого дня з відмітками. Факт — лише відмітки.
    var plan = { gym: 0, spanish: 0 }, fact = { gym: 0, spanish: 0 }, first = keys[0] || toKey, nowM = E.minOf(new Date(t)), T0 = todayKey(t);
    for (var q = fromKey < first ? first : fromKey; q <= toKey && q <= T0; q = E.addDays(q, 1)) { var c = colAt(q, H[q]); if (c && !(c === 'unknown' && q === T0 && !colOver(q, nowM))) col[c]++; ['gym', 'spanish'].forEach(function (w) { var x = E.session(db, q, w), h = H[q] || {}, done = (w === 'gym' ? h.gym : h.sp) === 'done'; if (done) fact[w]++; if (done || (x && !(w === 'spanish' && unsure(q)) && (q < T0 || x.e <= nowM))) plan[w]++; }); }
    return J({ plan: plan, fact: fact, from: fromKey, to: toKey, days: sum.days, total: sum.total, done: sum.done, missed: sum.missed, pct: sum.total ? Math.round(sum.done * 100 / sum.total) : 0,
      streak: cur, best: best, threshold: th, gym: gym, college: col, top: top, series: sel.map(function (k) { return { key: k, pct: H[k].pct, d: H[k].d, t: H[k].t }; }) });
  }

  function act(t, aJSON) { var a = JSON.parse(aJSON), msg = E.act(db, new Date(t), a); record(t); return J({ msg: msg || '' }); }
  function notifications(t, days, max) {
    return J(E.notifications(db, new Date(t), days || 5, max || 55).map(function (n) { return { id: n.id, at: n.at.getTime(), title: n.title, body: n.body || '', cat: n.cat, block: n.block || '' }; }));
  }

  // Налаштування: читання, зміна за шляхом, повна заміна з перевіркою.
  function cfg() { return J(db.cfg); }
  function defaults() { return J(DEF); }
  // Налаштування приймаються, лише якщо тиждень будується без помилок і без NaN.
  function validate(n) {
    var k = E.keyOf(new Date());
    for (var i = 0; i < 7; i++) { var D = E.buildDay(n, E.addDays(k, i), -1); if (!isFinite(D.wakeAt) || !isFinite(D.bed) || D.blocks.length < 3) throw new Error('Некоректний час підйому або сну'); D.blocks.forEach(function (b) { if (!isFinite(b.s) || !isFinite(b.e) || b.title == null) throw new Error('Розклад не будується: ' + E.addDays(k, i) + ' ' + b.id); }); }
    E.workPeriods(n).forEach(function (p) {
      if (!/^\d{4}-\d\d-\d\d$/.test(p.from) || !/^\d{4}-\d\d-\d\d$/.test(p.to) || p.from > p.to) throw new Error('Перевір дати практики');
      if (!(E.m(p.start) < E.m(p.end))) throw new Error('Кінець зміни має бути пізніше за початок');
      [p.from, p.to].forEach(function (q) { E.buildDay(n, q, -1).blocks.forEach(function (b) { if (!isFinite(b.s) || !isFinite(b.e) || b.title == null) throw new Error('День практики не будується: ' + q); }); });
    });
    // Звичайний тиждень перевіряється окремо: під час канікул його помилок не видно, доки вони не закінчаться.
    var plain = { cfg: Object.assign({}, n.cfg, { offPlan: {}, calendar: Object.assign({}, n.cfg.calendar, { off: [] }) }), state: { days: {}, events: [], tasks: [], hist: {}, shop: (n.state || {}).shop } };
    for (var z = 0, w = E.keyOf(new Date()); z < 7; z++, w = E.addDays(w, 1)) { var W = E.buildDay(plain, w, -1); if (!isFinite(W.wakeAt) || !isFinite(W.bed) || W.blocks.some(function (b) { return !isFinite(b.s) || !isFinite(b.e); })) throw new Error('Звичайний тиждень: некоректний час'); }
    // Шаблон канікул перевіряється на першому, середньому й останньому тижні свого діапазону.
    Object.keys(n.cfg.offPlan || {}).forEach(function (from) { var o = E.offAt(n, from), T = E.tplAt(n, from); if (!o || !T) return;
      // Тиждень від початку й тиждень після кожної зміни годин: саме там діють різні значення.
      [from].concat((n.cfg.offPlan[from].was || []).map(function (w) { return E.addDays(w.to, 1); })).forEach(function (s) {
        for (var j = 0, q = s; j < 7 && q <= o.to; j++, q = E.addDays(q, 1)) { var D = E.buildDay(n, q, -1); if (!isFinite(D.wakeAt) || !isFinite(D.bed)) throw new Error('Шаблон канікул: некоректний час'); D.blocks.forEach(function (b) { if (!isFinite(b.s) || !isFinite(b.e) || b.title == null) throw new Error('Шаблон канікул не будується: ' + q + ' ' + b.id); }); }
      }); });
    var v = E.view(n, new Date()); if (/NaN|undefined/.test(J([v.time, v.title, v.until]))) throw new Error('Некоректні дані');
    E.notifications(n, new Date(), 2);
  }
  // Для запису налаштувань мітки ⟨…⟩ лишаються як є: підставляти назви можна лише у відповідях для екрана.
  var J0 = function (x) { return JSON.stringify(x); };
  function check(c) { validate({ cfg: c, state: db.state }); }
  function setCfg(json) { var c = JSON.parse(json), old = db.cfg; try { check(c); db.cfg = c; return J({ ok: true }); } catch (e) { db.cfg = old; return J({ ok: false, err: e.message }); } }
  function setPath(path, valueJSON) {
    var c = E.clone(db.cfg), p = String(path).split('.'), o = c, v = JSON.parse(valueJSON);
    for (var i = 0; i < p.length - 1; i++) { if (o[p[i]] == null || typeof o[p[i]] !== 'object') o[p[i]] = /^\d+$/.test(p[i + 1]) && Array.isArray(o) ? [] : {}; o = o[p[i]]; }
    if (v === null) { if (Array.isArray(o)) o.splice(+p[p.length - 1], 1); else delete o[p[p.length - 1]]; } else o[p[p.length - 1]] = v;
    return setCfg(J0(c));
  }
  function resetPath(path) { var p = String(path).split('.'), o = DEF; for (var i = 0; i < p.length && o != null; i++) o = o[p[i]]; return setPath(path, J0(o === undefined ? null : o)); }

  // Стан: власні події, зміни одного дня, канікули.
  function saveEvent(json) {
    var x = JSON.parse(json); if (!x.name || !x.date || !x.s || !x.e) return J({ ok: false, err: 'Заповни назву, дату й час' });
    if (E.m(x.e) <= E.m(x.s)) return J({ ok: false, err: 'Кінець має бути пізніше за початок' });
    var L = db.state.events = db.state.events || []; if (!x.id) x.id = 'e' + Date.now().toString(36);
    var i = L.findIndex(function (q) { return q.id === x.id; }); if (i >= 0) L[i] = x; else L.push(x); return J({ ok: true, id: x.id });
  }
  function deleteEvent(id, onlyKey) {
    var L = db.state.events || [], x = L.find(function (q) { return q.id === id; }); if (!x) return J({ ok: false });
    if (onlyKey && x.rep && x.rep !== 'none') { x.skip = (x.skip || []).concat([onlyKey]); } else db.state.events = L.filter(function (q) { return q.id !== id; });
    return J({ ok: true });
  }
  function events() { return J(db.state.events || []); }
  function setDay(key, field, valueJSON) {
    var v = JSON.parse(valueJSON), bad = function (x) { return Array.isArray(x) && !(E.m(x[0]) < E.m(x[1])); };
    if ((field === 'over' && v && Object.keys(v).some(function (k) { return bad(v[k]); })) || (field === 'fact' && v && v.s && v.e && bad([v.s, v.e]))) return J({ ok: false, err: 'Кінець має бути пізніше за початок' });
    if (field === 'woke' && v && !(TIME.test(String(v)) && E.m(v) >= 180 && E.m(v) < 900)) return J({ ok: false, err: 'Час підйому — від 03:00 до 14:59' });
    var d = E.dayW(db, key);
    if (field === 'wake') { if (v) d.wake = v; else delete d.wake; }
    // Коли справді встав: факт дня, окремий від запланованого підйому.
    else if (field === 'woke') { if (v) d.woke = E.m(v); else delete d.woke; }
    else if (field === 'over') { d.over = d.over || {}; for (var k in v) { if (v[k]) d.over[k] = v[k]; else delete d.over[k]; } }
    else if (field === 'flag') { if (d.flags[v.f] === v.on) return J({ ok: true }); if (v.on) d.flags[v.f] = true; else delete d.flags[v.f]; }
    else if (field === 'home') { if (v) d.homeAt = v; else delete d.homeAt; }
    else if (field === 'fact') { if (v) d.fact = v; else { delete d.fact; if (d.b.work) delete d.b.work; } recordDay(key, Date.now()); }
    // Повернути план дня, не чіпаючи відміток.
    else if (field === 'plan') { ['over', 'wake', 'conf', 'homeAt', 'old'].forEach(function (k) { delete d[k]; }); d.flags = {}; Object.keys(d.b).forEach(function (k) { if (d.b[k].st === 'cancelled') delete d.b[k]; }); }
    // Перенести або скасувати одну справу на вибрану дату, зокрема майбутню.
    else if (field === 'at') { d.over = d.over || {}; var A = d.over.at = d.over.at || {}; if (v.t) A[v.id] = v.t; else delete A[v.id]; if (!Object.keys(A).length) delete d.over.at; }
    else if (field === 'cancel') { if (v.on) d.b[v.id] = { st: 'cancelled' }; else delete d.b[v.id]; }
    else if (field === 'clear') delete db.state.days[key];
    return J({ ok: true, day: db.state.days[key] || {} });
  }
  // Чекліст усередині справи (догляд, збори): коли відмічено все, справа виконана.
  function toggleItem(key, id, idx, t) {
    var d = E.dayW(db, key); d.chk = d.chk || {}; var L = d.chk[id] = d.chk[id] || [], i = L.indexOf(idx);
    if (i >= 0) L.splice(i, 1); else L.push(idx);
    var b = E.buildDay(db, key, nowFor(key, t)).blocks.find(function (q) { return q.id === id; }), all = b && b.items.length && b.items.every(function (_, j) { return L.indexOf(j) >= 0; });
    var S = d.b[id]; if (b && b.list) all = false; if (all && !(S && S.st === 'done')) { d.b[id] = { st: 'done', at: Math.min(1439, nowFor(key, t) < 0 ? b.e : Math.max(0, nowFor(key, t))) }; }
    else if (!all && !(b && b.list) && S && S.st === 'done' && i >= 0) delete d.b[id];
    record(t); return J({ ok: true, all: !!all });
  }
  function dayState(key) { return J(db.state.days[key] || {}); }
  function setOff(json) {
    var x = JSON.parse(json), c = E.clone(db.cfg), old = x.old || x, kind = x.kind || 'vacation';
    if (!x.remove && !(x.from <= x.to)) return J({ ok: false, err: 'Останній день має бути не раніше за перший' });
    c.calendar.off = (c.calendar.off || []).filter(function (o) { return !(o.from === old.from && o.to === old.to && o.name === old.name); });
    if (!x.remove && kind === 'vacation' && c.calendar.off.some(function (o) { return o.kind === 'vacation' && o.from <= x.to && x.from <= o.to; })) return J({ ok: false, err: 'Ці дати перетинаються з іншими канікулами' });
    c.offPlan = c.offPlan || {}; var bound = c.offPlan[old.from]; if (x.remove || x.old) delete c.offPlan[old.from];
    if (!x.remove && x.tpl !== undefined ? x.tpl : bound && !x.remove) { c.offPlan[x.from] = x.tpl === undefined ? bound : { tpl: x.tpl }; var np = c.offPlan[x.from]; if (bound && bound.tpl === np.tpl) { if (bound.set) np.set = bound.set; var kept = (bound.was || []).filter(function (w) { return w.to >= x.from; }); if (kept.length) np.was = kept; else delete np.was; } }
    else delete c.offPlan[x.from];
    var isNew = c.offPlan[x.from] && !(bound && bound.tpl);
    if (!x.remove) c.calendar.off.push({ from: x.from, to: x.to, name: x.name || 'Канікули', kind: x.kind || 'vacation' }); c.calendar.off.sort(function (a, b) { return a.from < b.from ? -1 : 1; });
    var res = setCfg(J0(c)); if (isNew && JSON.parse(res).ok) markOld(db, x.from, x.to); return res;
  }

  // Розділи довідки: догляд, їжа, покупки, коледж, транспорт.
  function care() {
    var C = db.cfg.care, lists = {};
    ['wake', 'hygieneAM', 'faceAM', 'hair', 'hairWash', 'pack', 'hygienePM', 'facePM', 'presleep'].forEach(function (n) {
      lists[n] = (C[n] || []).map(function (x) { if (x[0] !== '@') return { text: x, id: '' }; var p = C.products.find(function (q) { return q.id === x.slice(1); }); return p && !p.off && (!p.medication || p.confirmed === true) ? { text: p.short || p.name, id: p.id } : null; }).filter(Boolean);
    });
    return J({ products: C.products, lists: lists, notAdded: C.notAdded || [], source: C.source || '' });
  }
  function meals(dow) {
    var M = db.cfg.meals, key = E.keyOf(new Date());
    var menu = (M.menu[dow] || []).map(function (q) { var i = E.mealInfo(db, key, q); return { id: q.id, t: q.t, role: q.role, title: i.title, kcal: i.kcal, bzv: i.bzv, rows: i.ing.filter(function (x) { return x[1] != null; }).map(E.ingText), dishes: (q.d || []), go: !!q.go, pdfT: q.pdfT || '' }; });
    return J({ menu: menu, total: (M.totals || {})[dow] || null, note: (M.dayNotes || {})[dow] || '' });
  }
  // Значок страви за словом у назві: замість фото, яких у раціоні немає.
  var PICT = [[/вафл/, '🧇'], [/панкейк|млинц/, '🥞'], [/коктейл|смузі/, '🥤'], [/пудинг|чизкейк/, '🍮'], [/брауні|мафін|кульк|батончик/, '🍫'], [/коржик|бургер|пиріж/, '🍔'], [/піц/, '🍕'], [/сендвіч|тост/, '🥪'],
    [/буріто|кебаб|wrap/, '🌯'], [/тако|fajita|фахіт/, '🌮'], [/паст|макарон|болоньєз|alfredo/, '🍝'], [/креветк/, '🍤'], [/лосос|риб/, '🍣'], [/суп/, '🍲'], [/стейк/, '🥩'], [/курк|chicken|індичк/, '🍗'], [/яєчн|омлет|яйц/, '🍳'],
    [/рис/, '🍚'], [/гречк|вівсян|каш|oats/, '🥣'], [/йогурт|гранол/, '🥣'], [/банан/, '🍌'], [/виноград/, '🍇'], [/лохин|ягод/, '🫐'], [/груш/, '🍐'], [/яблук/, '🍎'], [/ківі/, '🥝'], [/фрукт/, '🍓'], [/салат/, '🥗'], [/картопл/, '🥔']];
  function pict(name) { var n = String(name || '').toLowerCase(), hit = PICT.filter(function (p) { return p[0].test(n); })[0]; return hit ? hit[1] : '🍽️'; }
  // Перша тривалість у кроці, у секундах: «6–8 хв» дає 6 хв, далі страву перевіряють. «За 5 хв до кінця» — не таймер.
  function timerOf(text) {
    var re = /(\d+)(?:–(\d+))? (хв|с)(?![а-яіїєґ])/gi, x;
    while ((x = re.exec(text))) { if (/за $/i.test(text.slice(0, x.index)) && /^ до кінця/.test(text.slice(re.lastIndex))) continue; var sec = +x[1] * (x[3].toLowerCase() === 'хв' ? 60 : 1); return sec >= 20 ? sec : 0; }
    return 0;
  }
  function dishes() {
    var M = db.cfg.meals, at = {};
    [1, 2, 3, 4, 5, 6, 0].forEach(function (w) { (M.menu[w] || []).forEach(function (q) { (q.d || []).forEach(function (id) { var a = at[id] = at[id] || { days: [], role: q.role || '' }; if (a.days.indexOf(w) < 0) a.days.push(w); }); }); });
    return J(Object.keys(M.dishes).map(function (id) {
      var d = M.dishes[id], u = at[id] || { days: [], role: '' }, steps = d.steps || [];
      return Object.assign({ id: id }, d, { steps: steps, ingText: (d.ing || []).map(E.ingText), timers: steps.map(timerOf), days: u.days, role: u.role, pict: pict(d.name) });
    }));
  }
  // Страви справи: сама їжа або найближча їжа після «Приготувати обід».
  function dishesFor(b, blocks) {
    if (b.meal) return b.meal.d || [];
    if (b.cat !== 'cook') return [];
    var m = blocks.filter(function (x) { return x.meal && x.s >= b.s && x.s - b.s <= 90; })[0]; return m ? m.meal.d || [] : [];
  }
  function mealInfo() { var M = db.cfg.meals; return J({ safety: M.safety || [], weigh: M.weigh || '', source: M.source || '' }); }
  function shop(t) { var L = E.shopList(db, todayKey(t)); return J({ items: L.map(function (x) { return { id: x.id, text: x.text, name: x.name, have: x.have, bought: x.bought, extra: String(x.extra || ''), es: (db.cfg.meals.es || {})[x.name] || '' }; }), unknown: L.unknown }); }
  function shopMark(id, field) { var s = db.state.shop; s[field] = s[field] || {}; if (s[field][id]) delete s[field][id]; else s[field][id] = true; return J({ ok: true }); }
  function shopReset() { db.state.shop.have = {}; db.state.shop.bought = {}; return J({ ok: true }); }
  function college() { var C = db.cfg.college; return J({ name: C.name || '', group: C.group || '', tutor: C.tutor || '', lessons: C.lessons, hours: C.hours, subjectNames: C.subjectNames || {}, notes: C.notes || {}, source: C.source || '' }); }
  function unconfirmed() { return J(db.cfg.unconfirmed || []); }

  function importText(text) {
    var r = E.importJSON(DEF, db, text); if (r.err) return J({ ok: false, err: r.err });
    db = r.db; db.state.hist = db.state.hist || {}; return J({ ok: true, msg: r.msg });
  }
  function importLegacy(text) {
    try {
      var old = JSON.parse(text), previous = old.state;
      if (old.type !== 'daily.backup' || !previous || typeof previous !== 'object') throw new Error('Немає історії в копії');
      var combined = E.merge(previous, db.state);
      ['tasks', 'events'].forEach(function (name) {
        var records = new Map();
        (previous[name] || []).concat(db.state[name] || []).forEach(function (item) { if (item && item.id != null) records.set(item.id, item); });
        combined[name] = Array.from(records.values());
      });
      combined.missing = Array.from(new Set((previous.missing || []).concat(db.state.missing || [])));
      combined.undo = null;
      var next = { cfg: db.cfg, state: combined };
      validate(next); db = next;
      db.state.hist = db.state.hist || {};
      Object.keys(previous.days || {}).sort().forEach(function (key) {
        if (!db.state.hist[key]) recordDay(key, Date.now());
      });
      return J({ ok: true, msg: 'Історію старого Daily додано' });
    } catch (e) { return J({ ok: false, err: e.message }); }
  }
  function reset() { db = E.open(DEF, null); db.state.hist = {}; return J({ ok: true }); }
  // Файл даних Daily (type: daily.defaults): перевірити, перш ніж Swift збереже його як нові початкові дані.
  function checkDefaults(text) {
    try { var c = JSON.parse(text), n = E.open(c, null); n.state.hist = {}; validate(n); return J({ ok: true }); }
    catch (e) { return J({ ok: false, err: 'Файл даних не пройшов перевірку: ' + e.message }); }
  }
  function checkImport(text, saved) {
    try { var n = E.open(JSON.parse(text), JSON.parse(saved)); validate(n); return J({ ok: true }); }
    catch (e) { return J({ ok: false, err: 'Імпорт несумісний зі збереженими змінами: ' + e.message }); }
  }
  // Поля, які користувач змінив сам, а оновлення теж змінює: діють правки користувача, доки він не вирішить інакше.
  function clash(next, mine) {
    var out = [], skip = { app: 1, notify: 1, design: 1 }, txt = function (v) { return v == null ? 'немає' : typeof v === 'object' ? (Array.isArray(v) && v.every(function (x) { return typeof x !== 'object'; }) ? v.join(' – ') : 'список') : String(v); };
    (function walk(o, path) {
      if (o && typeof o === 'object' && !Array.isArray(o) && !o.$dailyDeleted) { Object.keys(o).forEach(function (k) { if (path.length || !skip[k]) walk(o[k], path.concat(k)); }); return; }
      var p = path.join('.'), a = get(DEF || {}, p), b = get(next, p); if (JSON.stringify(a) === JSON.stringify(b) || JSON.stringify(b) === JSON.stringify(o)) return;
      var say = path[path.length - 1] === 'day' && typeof (b == null ? o : b) === 'number' ? function (v) { return v == null || v < 0 ? 'немає' : String(E.DAYS[v]).toLowerCase(); } : txt;
      out.push({ path: p, title: pathName(path), mine: o && o.$dailyDeleted ? 'прибрано' : say(o), plan: say(b) });
    })(mine || {}, []);
    return out.slice(0, 40);
  }
  function pathName(p) {
    var N1 = { week: 'Підйом і сон', gym: 'Тренування', spanish: 'Іспанська', meals: 'Харчування', care: 'Догляд', chores: 'Закупи й заготовки', transport: 'Транспорт', college: 'Коледж', calendar: 'Канікули та свята', periods: 'Практика', templates: 'Шаблон канікул', offPlan: 'Канікули', confirm: 'Підтвердження', alarms: 'Нагадування', offDay: 'Вихідні будні' };
    var N2 = { wake: 'підйом', bed: 'сон', lead: 'вечірня підготовка', shortEve: 'вечірня рутина', gym: 'тренування', spanish: 'іспанська', shopping: 'закупи', mealprep: 'заготовки', tpl: 'шаблон' }, w = p[0] === 'offPlan' ? p.map(function (x) { return N2[x]; }).filter(Boolean)[0] : '';
    var d = p.find(function (x) { return /^[0-6]$/.test(x); }); return (N1[p[0]] || p[0]) + (w ? ' · ' + w : '') + (d != null && p[0] !== 'care' ? ', ' + E.DAYS[+d].toLowerCase() : '');
  }
  function prepareImport(text, saved, fromDemo, replacementPaths) {
    try {
      var c = JSON.parse(text), p = JSON.parse(saved), paths = JSON.parse(replacementPaths || '[]');
      if (p.type !== 'daily.backup') throw new Error('Невідома копія');
      p.cfg = p.cfg || {};
      // Only presentation and notification preferences carry over from the sample profile.
      // Preserve the saved state, including history, tasks, and events.
      if (fromDemo) {
        var preferences = {};
        ['app', 'notify', 'design'].forEach(function (k) { if (p.cfg[k] !== undefined) preferences[k] = p.cfg[k]; });
        p.cfg = preferences;
      }
      paths.forEach(function (path) {
        if (typeof path !== 'string' || path.split('.').some(function (k) { return !k || k === '__proto__' || k === 'constructor' || k === 'prototype'; })) return;
        var parts = path.split('.'), o = p.cfg;
        for (var i = 0; i < parts.length - 1; i++) { o = o && o[parts[i]]; }
        if (o && typeof o === 'object') delete o[parts[parts.length - 1]];
      });
      // Нові канікули з шаблоном: давні правки цих дат позначаються, щоб користувач сам вибрав варіант.
      p.state = p.state || {}; var had = (DEF && DEF.offPlan) || {}; Object.keys(c.offPlan || {}).forEach(function (from) { if (had[from]) return; var o = ((c.calendar || {}).off || []).find(function (x) { return x.from === from; }); if (o) markOld(p, o.from, o.to); });
      validate(E.open(c, p));
      return J({ ok: true, packed: JSON.stringify(p), conflicts: fromDemo ? [] : clash(c, p.cfg) });
    } catch (e) { return J({ ok: false, err: 'Імпорт несумісний зі збереженими змінами: ' + e.message }); }
  }

  var api = { sig: sig, horizon: horizon, mode: mode, sleep: sleep, setSleep: setSleep, resetSleep: resetSleep, ranges: ranges, rangePlan: rangePlan, setRange: setRange, resetRange: resetRange, templates: templates, copyTemplate: copyTemplate, settle: settle, builds: function () { return E.stat(); }, init: init, pack: pack, view: view, timeline: timeline, day: day, month: month, record: record, stats: stats, act: act, notifications: notifications,
    cfg: cfg, defaults: defaults, setCfg: setCfg, setPath: setPath, resetPath: resetPath, saveEvent: saveEvent, deleteEvent: deleteEvent, events: events,
    setDay: setDay, dayState: dayState, toggleItem: toggleItem, setOff: setOff, care: care, meals: meals, dishes: dishes, mealInfo: mealInfo, shop: shop, shopMark: shopMark, shopReset: shopReset,
    college: college, unconfirmed: unconfirmed, importText: importText, importLegacy: importLegacy, reset: reset, checkDefaults: checkDefaults, checkImport: checkImport, prepareImport: prepareImport, asks: asks, answer: answer, work: work, alarm: function (key) { return J(E.alarmPlan(db, key)); } };
  // Збудовані дні пам'ятаються, доки дані не змінилися: будь-яка дія, що пише, починає з чистого кешу.
  var WRITE = ['init', 'act', 'answer', 'settle', 'setCfg', 'setPath', 'resetPath', 'setSleep', 'resetSleep', 'setRange', 'resetRange', 'copyTemplate', 'saveEvent', 'deleteEvent', 'setDay', 'toggleItem', 'setOff', 'shopMark', 'shopReset', 'importText', 'importLegacy', 'reset', 'checkDefaults', 'checkImport', 'prepareImport'];
  WRITE.forEach(function (n) { var f = api[n]; api[n] = function () { E.memo(null); try { return f.apply(null, arguments); } finally { E.memo(db); } }; });
  return api;
})();
