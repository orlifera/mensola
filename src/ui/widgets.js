// Every widget: tone (colour), size (tall|mid|low), face() for the tile, pop() for the card above it.
(function () {
  const { h, icon, calc, UNITS, convert } = L;
  const loc = 'en-GB', pad = n => String(n).padStart(2, '0'), mmss = s => `${pad(Math.floor(s / 60))}:${pad(Math.floor(s % 60))}`;
  const call = async (n, ...a) => { const r = await app.call(n, ...a); if (r.error) throw new Error(r.error); return r.ok; };
  const cfg = (w, v) => app.set(['widget', w.id], v), data = (k, v) => app.set(['data', ...[].concat(k)], v);
  const btn = (label, onclick, cls = '') => h('button', { class: cls, onclick }, label);
  const ib = (name, label, onclick, cls = '') => h('button', { class: 'ib ' + cls, title: label, 'aria-label': label, onclick }, icon(name));
  const big = (t, ...x) => h('b', { class: 'big' }, t, ...x), sub = t => h('small', {}, t);
  const empty = t => h('p', { class: 'empty' }, t);
  const gb = n => n >= 1e12 ? (n / 1e12).toFixed(1) + ' TB' : Math.round(n / 1e9) + ' GB';
  const short = n => Math.abs(n) >= 1e6 ? (n / 1e6).toFixed(1) + 'M' : Math.abs(n) >= 1e4 ? (n / 1e3).toFixed(1) + 'k' : n.toLocaleString(loc, { maximumFractionDigits: 2 });
  const sky = c => c === 0 ? ['Clear', 'sun'] : c <= 2 ? ['Some cloud', 'cloud'] : c === 3 ? ['Overcast', 'cloud'] : c <= 48 ? ['Fog', 'fog'] : c <= 67 ? ['Rain', 'rain'] : c <= 77 ? ['Snow', 'snow'] : c <= 82 ? ['Showers', 'rain'] : c <= 86 ? ['Snow showers', 'snow'] : ['Thunderstorm', 'storm'];
  const row = (...k) => h('div', { class: 'row' }, k);
  function form(label, placeholder, value, go, button = 'Save') {
    const input = h('input', { placeholder, value: value || '', 'aria-label': label });
    return h('form', { class: 'form', onsubmit: e => { e.preventDefault(); go(input.value.trim(), input); } }, h('label', {}, label), row(input, h('button', { class: 'main' }, button)));
  }
  const dayName = d => { const a = new Date(), b = new Date(d), n = Math.round((new Date(b.getFullYear(), b.getMonth(), b.getDate()) - new Date(a.getFullYear(), a.getMonth(), a.getDate())) / 864e5); return n === 0 ? 'Today' : n === 1 ? 'Tomorrow' : b.toLocaleDateString(loc, { weekday: 'long', day: 'numeric', month: 'short' }); };
  const hm = (d, tz) => new Date(d).toLocaleTimeString(loc, { hour: '2-digit', minute: '2-digit', timeZone: tz });
  // Fetches with a remembered answer per widget; redraws when it lands.
  const got = {};
  function fetched(w, key, load, ctx, every = 600000) {
    const g = got[w.id] ||= {}; if (g.key !== key) Object.assign(g, { key, value: null, error: null, at: 0, busy: false });
    if (key && !g.busy && Date.now() - g.at > (g.error ? 60000 : every)) { g.busy = true; const k = key; load().then(v => { if (g.key === k) { g.value = v; g.error = null; } }, e => { if (g.key === k) g.error = e.message; }).finally(() => { if (g.key === k) { g.busy = false; g.at = Date.now(); ctx.redraw(); } }); }
    return g;
  }
  const W = {};

  W.clock = { name: 'Clock', about: 'Time and date, plus other time zones', tone: 0, size: 'tall', every: 1,
    face: () => [big(hm(Date.now())), sub(new Date().toLocaleDateString(loc, { weekday: 'short', day: 'numeric', month: 'short' }))],
    pop(el, w) {
      const list = h('div'), pick = h('select', { 'aria-label': 'Add a time zone', onchange: () => { const z = w().cfg.zones || []; if (pick.value && !z.includes(pick.value)) cfg(w(), { zones: [...z, pick.value] }); pick.value = ''; } }, h('option', { value: '' }, 'Add a time zone…'), Intl.supportedValuesOf('timeZone').map(z => h('option', { value: z }, z.replace(/_/g, ' '))));
      el.append(list, pick);
      return () => { const z = w().cfg.zones || []; list.replaceChildren(...(z.length ? z.map(t => h('div', { class: 'line' }, h('span', { class: 'grow' }, t.split('/').pop().replace(/_/g, ' '), h('small', {}, new Date().toLocaleDateString(loc, { weekday: 'long', timeZone: t }))), h('b', { class: 'num' }, hm(Date.now(), t)), ib('x', 'Remove', () => cfg(w(), { zones: z.filter(q => q !== t) })))) : [empty('Add a city to see its time next to yours.')])); };
    } };

  W.weather = { name: 'Weather', about: 'Now and the next five days', tone: 1, size: 'mid', every: 60,
    get: (w, c) => fetched(w, w.cfg.lat != null ? `${w.cfg.lat},${w.cfg.lon}` : '', () => call('weather', { lat: w.cfg.lat, lon: w.cfg.lon }), c, 900000),
    face(w, c) { if (w.cfg.lat == null) return [icon('sun'), sub('Set your city')]; const g = this.get(w, c), v = g.value; if (!v) return [icon('cloud'), sub(g.error || w.cfg.city)]; const s = sky(v.code); return [h('div', { class: 'row' }, big(Math.round(v.temp) + '°'), icon(s[1] === 'sun' && !v.day ? 'moon' : s[1])), sub(w.cfg.city)]; },
    pop(el, w, c) {
      const out = h('div'), hits = h('div');
      el.append(out, form('City', 'Follonica', '', async q => { if (!q) return; hits.replaceChildren(empty('Searching…')); try { const r = await call('cities', q); hits.replaceChildren(...(r.length ? r.map(x => h('button', { class: 'line pick', onclick: () => { cfg(w(), { city: x.name, lat: x.lat, lon: x.lon }); hits.replaceChildren(); } }, h('span', { class: 'grow' }, x.name, h('small', {}, x.area)))) : [empty('No city by that name.')])); } catch (e) { hits.replaceChildren(empty(e.message)); } }, 'Find'), hits);
      return () => { if (w().cfg.lat == null) return out.replaceChildren(); const g = this.get(w(), c), v = g.value; out.replaceChildren(...(v ? [h('p', { class: 'lead' }, `${sky(v.code)[0]}, wind ${Math.round(v.wind)} km/h`), ...v.days.map(d => h('div', { class: 'line' }, icon(sky(d.code)[1]), h('span', { class: 'grow' }, dayName(d.date + 'T12:00')), h('small', {}, d.rain ? d.rain + '% rain' : ''), h('b', { class: 'num' }, `${Math.round(d.hi)}° / ${Math.round(d.lo)}°`)))] : [empty(g.error || 'Loading…')])); };
    } };

  const pics = {};
  const pic = (i, c) => { if (i.kind === 'url') return h('span', { class: 'mono' }, (i.name || '?')[0].toUpperCase()); if (!(i.target in pics)) { pics[i.target] = null; call('icon', i.target).then(u => { pics[i.target] = u; c.redraw(); }, () => {}); } return pics[i.target] ? h('img', { src: pics[i.target], alt: '', draggable: false }) : h('span', { class: 'mono' }, i.name[0]); };
  const addPaths = (w, list) => { const items = w.cfg.items || []; cfg(w, { items: [...items, ...list.filter(d => !items.some(i => i.target === d.path)).map(d => ({ kind: 'path', target: d.path, name: d.name }))] }); };
  W.launcher = { name: 'Launcher', about: 'Apps, folders, files and web links', tone: 5, size: 'mid', wide: true,
    face(w, c) { const it = w.cfg.items || []; return [h('div', { class: 'apps' }, it.map(i => h('button', { class: 'appb', title: i.name, 'aria-label': 'Open ' + i.name, onclick: e => { e.stopPropagation(); c.close(); call('open', i.target); } }, pic(i, c))), h('span', { class: 'appb add', title: 'Edit launcher' }, icon('plus')))]; },
    drop: async (w, files) => addPaths(w, await call('describe', files)),
    pop(el, w, c) {
      const list = h('div', { class: 'scroll' }); el.append(list, row(btn('Add apps, folders or files…', async () => addPaths(w(), await call('choose')), 'main')), form('Web link', 'https://', '', (v, i) => { if (!v) return; const u = /^\w+:/.test(v) ? v : 'https://' + v; try { const n = new URL(u); cfg(w(), { items: [...(w().cfg.items || []), { kind: 'url', target: n.href, name: n.hostname.replace(/^www\./, '') }] }); i.value = ''; } catch { i.select(); } }, 'Add'));
      return () => { const it = w().cfg.items || [], mv = (i, n) => { const a = [...it], [x] = a.splice(i, 1); a.splice(i + n, 0, x); cfg(w(), { items: a }); }; list.replaceChildren(...(it.length ? it.map((i, n) => h('div', { class: 'line' }, h('span', { class: 'thumb' }, pic(i, c)), h('span', { class: 'grow cut' }, i.name), n > 0 && ib('up', 'Move earlier', () => mv(n, -1)), ib('x', 'Remove ' + i.name, () => cfg(w(), { items: it.filter(q => q !== i) })))) : [empty('Nothing pinned yet. You can also drop apps straight onto the tile.')])); };
    } };

  const appName = p => p.split('/').pop().replace(/\.app$/, ''), dur = s => s >= 3600 ? `${Math.floor(s / 3600)}h ${Math.round(s % 3600 / 60)}m` : `${Math.max(1, Math.round(s / 60))}m`;
  const ranked = c => { const tot = {}; for (const d of Object.values(c.state.data.usage || {})) for (const [p, s] of Object.entries(d)) tot[p] = (tot[p] || 0) + s; return Object.entries(tot).sort((a, b) => b[1] - a[1]); };
  W.topapps = { name: 'Most used', about: 'The apps you spend the most time in, ranked automatically', tone: 5, size: 'mid', wide: true,
    face(w, c) { const top = ranked(c).slice(0, w.cfg.count || 5); if (!top.length) return [icon('star'), sub('Learning your apps')];
      return [h('div', { class: 'apps' }, top.map(([p]) => h('button', { class: 'appb', title: appName(p), 'aria-label': 'Open ' + appName(p), onclick: e => { e.stopPropagation(); c.close(); call('open', p); } }, pic({ kind: 'path', target: p, name: appName(p) }, c))))]; },
    pop(el, w, c) {
      const list = h('div', { class: 'scroll' }), n = h('select', { 'aria-label': 'How many to show', onchange: () => cfg(w(), { count: +n.value }) }, [3, 4, 5, 6, 8].map(v => h('option', { value: v, selected: v === (w().cfg.count || 5) }, v + ' apps')));
      el.append(list, h('label', { class: 'line' }, h('span', { class: 'grow' }, 'Show on the bar'), n), row(btn('Start over', () => call('clearUsage'))), h('p', { class: 'hint' }, 'Counts the app in front while you are at the Mac. Covers the last 7 days and stays on this Mac.'));
      return () => { const r = ranked(c).slice(0, 10), day = Object.keys(c.state.data.usage || {}).pop(), now = (c.state.data.usage || {})[day] || {}, max = r[0]?.[1] || 1;
        list.replaceChildren(...(r.length ? r.map(([p, s]) => h('button', { class: 'line pick', onclick: () => { c.close(); call('open', p); } }, h('span', { class: 'thumb' }, pic({ kind: 'path', target: p, name: appName(p) }, c)), h('span', { class: 'grow' }, h('span', { class: 'cut' }, appName(p)), h('i', { class: 'use', style: { '--v': s / max * 100 + '%' } })), h('b', { class: 'num' }, dur(s)))) : [empty('Nothing yet. Keep working and your apps appear here within a minute.')])); };
    } };

  W.todos = { name: 'To-do', about: 'A short list you can tick off', tone: 3, size: 'tall',
    face: (w, c) => { const t = c.state.data.todos, o = t.filter(x => !x.done); return [big(String(o.length)), h('small', { class: 'cut' }, o.length ? o[0].text : t.length ? 'All done' : 'Nothing to do')]; },
    pop(el, w, c) {
      const list = h('div', { class: 'scroll' }), inp = h('input', { placeholder: 'Add a task and press Return', 'aria-label': 'New task' });
      el.append(h('form', { class: 'row', onsubmit: e => { e.preventDefault(); const t = inp.value.trim(); if (t) { data('todos', [...c.state.data.todos, { id: crypto.randomUUID(), text: t, done: false }]); inp.value = ''; } } }, inp), list, row(btn('Clear finished', () => data('todos', c.state.data.todos.filter(t => !t.done)))));
      return () => { const t = c.state.data.todos; list.replaceChildren(...[...t].sort((a, b) => a.done - b.done).map(x => h('div', { class: 'line' + (x.done ? ' done' : '') }, h('label', { class: 'row grow' }, h('input', { type: 'checkbox', checked: x.done, onchange: () => data('todos', t.map(q => q.id === x.id ? { ...q, done: !q.done } : q)) }), h('span', {}, x.text)), ib('x', 'Delete task', () => data('todos', t.filter(q => q.id !== x.id)))))); };
    } };

  W.notes = { name: 'Note', about: 'One page of plain text, always there', tone: 1, size: 'mid',
    face: (w, c) => { const n = c.state.data.note.trim(); return [icon('note'), h('small', { class: 'cut' }, n.split('\n')[0] || 'Empty note')]; },
    pop(el, w, c) { let t; el.append(h('textarea', { rows: 11, value: c.state.data.note, placeholder: 'Write anything. It saves as you type.', 'aria-label': 'Note', oninput: e => { clearTimeout(t); const v = e.target.value; t = setTimeout(() => data('note', v), 250); } })); } };

  const left = f => f.running ? Math.max(0, Math.ceil((f.endsAt - Date.now()) / 1000)) : f.left;
  W.focus = { name: 'Focus timer', about: 'Timed sessions with a finish alert', tone: 2, size: 'tall', every: 1,
    face: (w, c) => { const f = c.state.data.focus, p = 1 - left(f) / (f.minutes * 60); return [h('i', { class: 'fill', style: { height: p * 100 + '%' } }), big(mmss(left(f))), sub(f.running ? 'Focusing' : f.done ? `${f.done} done today` : 'Focus')]; },
    pop(el, w, c) {
      const t = h('div', { class: 'huge num' }), go = h('button', { class: 'main' }), F = () => c.state.data.focus, count = h('p', { class: 'lead' });
      go.onclick = () => { const f = F(); data('focus', f.running ? { ...f, running: false, left: left(f) } : { ...f, running: true, endsAt: Date.now() + f.left * 1000 }); };
      const mins = h('div', { class: 'seg' }); el.append(t, count, mins, row(go, btn('Reset', () => data('focus', { ...F(), running: false, left: F().minutes * 60 }))));
      let drawn; return () => { const f = F(); t.textContent = mmss(left(f)); go.textContent = f.running ? 'Pause' : f.left < f.minutes * 60 ? 'Resume' : 'Start'; count.textContent = f.done === 1 ? '1 session finished today' : `${f.done} sessions finished today`; if (drawn !== f.minutes) { drawn = f.minutes; mins.replaceChildren(...[5, 15, 25, 45, 60].map(m => h('button', { 'aria-pressed': String(m === f.minutes), onclick: () => data('focus', { ...F(), minutes: m, left: m * 60, running: false }) }, m + ' min'))); } };
    } };

  W.water = { name: 'Water', about: 'Count glasses, with optional reminders', tone: 0, size: 'mid',
    face: (w, c) => { const d = c.state.data.water; return [h('i', { class: 'fill', style: { height: Math.min(100, d.glasses / d.goal * 100) + '%' } }), big(`${d.glasses}/${d.goal}`), sub('glasses')]; },
    pop(el, w, c) { const D = () => c.state.data.water, put = v => data('water', { ...D(), ...v }), t = h('div', { class: 'huge num' }), goal = h('input', { type: 'number', min: 1, max: 20, value: D().goal, onchange: e => put({ goal: Math.max(1, Math.min(20, +e.target.value || 8)) }) }), ev = h('select', { onchange: e => put({ every: +e.target.value, last: Date.now() }) }, [[0, 'Off'], [45, 'Every 45 min'], [60, 'Every hour'], [90, 'Every 90 min'], [120, 'Every 2 hours']].map(([v, l]) => h('option', { value: v, selected: v === D().every }, l)));
      el.append(t, row(btn('Add a glass', () => put({ glasses: D().glasses + 1, last: Date.now() }), 'main'), btn('Undo', () => put({ glasses: Math.max(0, D().glasses - 1) }))), h('label', { class: 'line' }, h('span', { class: 'grow' }, 'Daily goal'), goal), h('label', { class: 'line' }, h('span', { class: 'grow' }, 'Remind me, 9:00 to 21:00'), ev)); return () => { t.textContent = `${D().glasses} of ${D().goal}`; }; } };

  W.media = { name: 'Now playing', about: 'Controls for Spotify and Music', tone: 4, size: 'mid', wide: true,
    face(w, c) { const m = c.live.media; const go = a => e => { e.stopPropagation(); call('media', a).then(v => { c.live.media = v; c.redraw(); }, () => {}); };
      if (!m || !m.title) return [icon('play'), sub('Nothing playing')];
      return [h('div', { class: 'row media' }, m.cover && h('img', { class: 'cover', src: m.cover, alt: '' }), h('div', { class: 'grow' }, h('b', { class: 'cut' }, m.title), h('small', { class: 'cut' }, m.artist)), ib('prev', 'Previous track', go('prev')), ib(m.state === 'playing' ? 'pause' : 'play', m.state === 'playing' ? 'Pause' : 'Play', go('toggle')), ib('next', 'Next track', go('next')))]; },
    pop(el, w, c) { return () => { const m = c.live.media; el.replaceChildren(...(m && m.title ? [m.cover ? h('img', { class: 'art', src: m.cover, alt: '' }) : '', h('h3', {}, m.title), h('p', { class: 'lead' }, `${m.artist}, in ${m.app}`)] : [empty('Start something in Spotify or Music and it shows up here. macOS asks once if Mensola may control the player.')])); }; } };

  W.files = { name: 'File tray', about: 'Drop files here, drag them out later', tone: 3, size: 'low',
    face: (w, c) => { const n = c.state.data.files.length; return [h('div', { class: 'row' }, icon('file'), big(String(n))), sub(n ? 'in the tray' : 'Drop files')]; },
    drop: (w, files, c) => data('files', [...new Set([...c.state.data.files, ...files])].slice(-50)),
    pop(el, w, c) { const list = h('div', { class: 'scroll' }); el.append(list, row(btn('Empty tray', () => data('files', [])))); let k; return async () => { const f = c.state.data.files, j = f.join('\n'); if (k === j) return; k = j; const d = await call('describe', f); list.replaceChildren(...(d.length ? d.map(x => h('div', { class: 'line pick', draggable: true, title: 'Drag out, or click to open', ondragstart: e => { e.preventDefault(); app.drag(x.path); }, onclick: () => call('open', x.path) }, icon(x.size == null ? 'folder' : 'file'), h('span', { class: 'grow cut' }, x.name), ib('x', 'Take out of the tray', e => { e.stopPropagation(); data('files', f.filter(q => q !== x.path)); }))) : [empty('Drop files on the tile to park them. The originals stay where they are.')])); }; } };

  W.system = { name: 'System', about: 'Processor, memory, disk and battery', tone: 4, size: 'tall',
    face: (w, c) => { const s = c.live.system; const bar = (n, v) => h('div', { class: 'meter' }, h('small', {}, n), h('i', { style: { '--v': v + '%' } }), h('small', { class: 'num' }, v + '%')); return s ? [h('div', { class: 'meters' }, bar('CPU', s.cpu), bar('Mem', s.mem), s.battery && bar('Bat', s.battery.pct))] : [sub('Reading…')]; },
    pop(el, w, c) { return () => { const s = c.live.system; if (!s) return; const l = (a, b) => h('div', { class: 'line' }, h('span', { class: 'grow' }, a), h('b', { class: 'num' }, b)); el.replaceChildren(l('Processor', s.cpu + '%'), l('Memory in use', `${(s.used / 2 ** 30).toFixed(1)} of ${Math.round(s.total / 2 ** 30)} GB`), s.disk ? l('Disk free', `${gb(s.disk.free)} of ${gb(s.disk.total)}`) : '', s.battery ? l('Battery', `${s.battery.pct}%${s.battery.charging ? ', plugged in' : ''}`) : '', l('On for', `${Math.floor(s.uptime / 86400)}d ${Math.floor(s.uptime % 86400 / 3600)}h`)); }; } };

  W.controls = { name: 'Quick controls', about: 'Volume, dark mode, stay awake, screenshot', tone: 2, size: 'mid',
    face: (w, c) => [h('div', { class: 'row' }, icon('gear'), c.live.awake ? icon('cup') : ''), sub(c.live.awake ? 'Staying awake' : 'Controls')],
    pop(el, w, c) { const v = h('input', { type: 'range', min: 0, max: 100, 'aria-label': 'Volume', onchange: () => call('setVolume', { level: +v.value, muted: false }) }), aw = h('input', { type: 'checkbox', role: 'switch', onchange: async () => { c.live.awake = await call('awake', aw.checked); c.redraw(); } }); call('volume').then(x => { if (x) v.value = x.level; }); call('awake').then(x => { aw.checked = x; });
      el.append(h('div', { class: 'line' }, icon('speaker'), v), h('label', { class: 'line' }, icon('cup'), h('span', { class: 'grow' }, 'Keep the Mac awake'), aw), h('div', { class: 'grid2' }, btn([icon('moon'), 'Light or dark'], () => call('darkMode')), btn([icon('shot'), 'Screenshot'], () => { c.close(); call('screenshot'); }), btn([icon('power'), 'Screen off'], () => call('displayOff'))), h('p', { class: 'hint' }, 'Screenshots go to the clipboard. macOS asks for permission the first time.')); } };

  W.clipboard = { name: 'Clipboard', about: 'The last 30 things you copied', tone: 5, size: 'low',
    face: (w, c) => [h('div', { class: 'row' }, icon('clip'), big(String(c.live.clips.length))), h('small', { class: 'cut' }, c.live.clips[0] ? c.live.clips[0].trim().slice(0, 40) : 'Copy something')],
    pop(el, w, c) { const list = h('div', { class: 'scroll' }); el.append(list, row(btn('Clear', () => call('clearClips'))), h('p', { class: 'hint' }, 'Forgotten when you quit. Text that password managers mark as secret is skipped.')); return () => list.replaceChildren(...(c.live.clips.length ? c.live.clips.map(t => h('button', { class: 'line pick', onclick: () => { call('copy', t); c.close(); } }, h('span', { class: 'cut' }, t.trim().slice(0, 120)))) : [empty('Copied text collects here. Click an entry to copy it again.')])); } };

  W.calc = { name: 'Calculator', about: 'Sums, units and currencies', tone: 1, size: 'low', face: (w, c) => [big(c.live.ans ?? '='), sub('Calculator')],
    pop(el, w, c) {
      const out = h('div', { class: 'huge num' }, '0'), q = h('input', { placeholder: '(120 + 35) * 1.22', 'aria-label': 'Sum' });
      q.oninput = () => { if (!q.value.trim()) return (out.textContent = '0'); try { const v = calc(q.value); out.textContent = v.toLocaleString(loc, { maximumFractionDigits: 8 }); c.live.ans = short(v); } catch { out.textContent = '…'; } }; q.onkeydown = e => { if (e.key === 'Enter') { try { call('copy', String(calc(q.value))); out.textContent += ' copied'; c.redraw(); } catch {} } };
      const G = { ...UNITS }, kind = h('select', { 'aria-label': 'Kind' }, [...Object.keys(G), 'Currency'].map(k => h('option', {}, k))), n = h('input', { type: 'number', value: 1, step: 'any', 'aria-label': 'Amount' }), a = h('select', { 'aria-label': 'From' }), b = h('select', { 'aria-label': 'To' }), res = h('b', { class: 'num res' }); let rates;
      const run = () => { const v = +n.value; let r; if (kind.value === 'Currency') { if (!rates) return; r = v * rates.rates[b.value] / rates.rates[a.value]; } else r = convert(kind.value, v, a.value, b.value); res.textContent = `${v.toLocaleString(loc)} ${a.value} = ${r.toLocaleString(loc, { maximumSignificantDigits: 6 })} ${b.value}`; };
      const fill = async () => { let k = Object.keys(G[kind.value] || {}), p = 1; if (kind.value === 'Currency') { try { rates = await call('rates'); k = Object.keys(rates.rates); p = k.indexOf('USD'); } catch (e) { res.textContent = e.message; return; } } a.replaceChildren(...k.map(x => h('option', {}, x))); b.replaceChildren(...k.map(x => h('option', {}, x))); b.selectedIndex = p; run(); };
      kind.onchange = fill; n.oninput = a.onchange = b.onchange = run; el.append(out, q, h('p', { class: 'hint' }, 'Return copies the result.'), h('hr'), row(kind, n), row(a, b), res); fill();
    } };

  W.calendar = { name: 'Calendar', about: 'Month view and events from a calendar link', tone: 2, size: 'tall', every: 60,
    get: (w, c) => fetched(w, w.cfg.url || '', () => call('events', w.cfg.url), c, 300000),
    face(w, c) { const g = this.get(w, c), n = (g.value || []).find(e => !e.allDay && e.start > Date.now()); if (!n) return [big(String(new Date().getDate())), sub(new Date().toLocaleDateString(loc, { month: 'long' }))]; const m = Math.round((n.start - Date.now()) / 60000); return [big(m < 60 ? m + ' min' : hm(n.start)), h('small', { class: 'cut' }, n.title)]; },
    pop(el, w, c) {
      const d = new Date(), y = d.getFullYear(), m = d.getMonth(), off = (new Date(y, m, 1).getDay() + 6) % 7, days = new Date(y, m + 1, 0).getDate(), ev = h('div', { class: 'scroll sm' });
      el.append(h('h3', {}, d.toLocaleDateString(loc, { month: 'long', year: 'numeric' })), h('div', { class: 'month' }, [...'MTWTFSS'].map(x => h('small', {}, x)), Array.from({ length: off }, () => h('span')), Array.from({ length: days }, (_, i) => h('span', { class: i + 1 === d.getDate() ? 'now' : '' }, String(i + 1)))), ev, h('details', {}, h('summary', {}, 'Calendar link'), form('Secret iCal address', 'https://calendar.google.com/…/basic.ics', w().cfg.url, v => cfg(w(), { url: v })), h('p', { class: 'hint' }, 'In Google Calendar: Settings, your calendar, Integrate calendar. It stays on this Mac.')));
      return () => { if (!w().cfg.url) return ev.replaceChildren(); const g = this.get(w(), c); let last; ev.replaceChildren(...(g.value ? g.value.length ? g.value.flatMap(e => { const k = dayName(Math.max(e.start, Date.now())), r = h('div', { class: 'line' }, h('b', { class: 'num time' }, e.allDay ? 'All day' : hm(e.start)), h('span', { class: 'grow cut' }, e.title)); return k === last ? [r] : (last = k, [h('h4', {}, k), r]); }) : [empty('Nothing in the next two weeks.')] : [empty(g.error || 'Loading…')])); };
    } };

  W.github = { name: 'GitHub repo', about: 'Stars and open issues of a public repo', tone: 4, size: 'mid', every: 60,
    get: (w, c) => fetched(w, w.cfg.repo || '', () => call('github', w.cfg.repo), c),
    face(w, c) { if (!w.cfg.repo) return [icon('star'), sub('Choose a repo')]; const g = this.get(w, c), v = g.value; return v ? [h('div', { class: 'row' }, icon('star'), big(short(v.stars))), h('small', { class: 'cut' }, v.name.split('/')[1])] : [icon('star'), sub(g.error || 'Loading…')]; },
    pop(el, w, c) { const o = h('div'); el.append(o, form('Public repository', 'owner/repository', w().cfg.repo, v => cfg(w(), { repo: v.replace(/^https?:\/\/github\.com\//, '').replace(/\/$/, '') }))); return () => { if (!w().cfg.repo) return; const g = this.get(w(), c), v = g.value, l = (a, b) => h('div', { class: 'line' }, h('span', { class: 'grow' }, a), h('b', { class: 'num' }, b)); o.replaceChildren(...(v ? [h('h3', {}, v.name), l('Stars', v.stars.toLocaleString(loc)), l('Forks', v.forks.toLocaleString(loc)), l('Open issues and pull requests', v.issues.toLocaleString(loc)), l('Last push', new Date(v.pushed).toLocaleDateString(loc, { day: 'numeric', month: 'short', year: 'numeric' })), row(btn('Open on GitHub', () => call('open', v.url)))] : [empty(g.error || 'Loading…')])); }; } };

  W.number = { name: 'Live number', about: 'Any number from a JSON address', tone: 0, size: 'mid', every: 60,
    get: (w, c) => fetched(w, w.cfg.url ? w.cfg.url + '|' + (w.cfg.path || '') : '', () => call('number', { url: w.cfg.url, path: w.cfg.path }), c, 300000),
    face(w, c) { if (!w.cfg.url) return [big('123'), sub('Set a source')]; const g = this.get(w, c); return [big(g.value != null ? short(g.value) : '–'), h('small', { class: 'cut' }, g.error || w.cfg.label || 'Live number')]; },
    pop(el, w, c) { const f = {}, inp = (k, l, p) => h('label', { class: 'stack' }, l, f[k] = h('input', { placeholder: p, value: w().cfg[k] || '' })), o = h('p', { class: 'lead' }); el.append(o, h('form', { class: 'stack', onsubmit: e => { e.preventDefault(); cfg(w(), { label: f.label.value.trim(), url: f.url.value.trim(), path: f.path.value.trim() }); } }, inp('label', 'Label', 'Visitors today'), inp('url', 'JSON address', 'https://example.com/stats.json'), inp('path', 'Path to the number', 'data.visitors'), h('button', { class: 'main' }, 'Save')), h('p', { class: 'hint' }, 'Checked every five minutes. Point it at an endpoint of your own for sales, users or signups.')); return () => { const g = this.get(w(), c); o.textContent = !w().cfg.url ? '' : g.error || (g.value != null ? `Now ${g.value.toLocaleString(loc)}` : 'Loading…'); }; } };

  const ago = d => new Date(Date.now() - d * 864e5).toISOString(), midnight = () => { const d = new Date(); d.setHours(0, 0, 0, 0); return d.toISOString(); };
  const needLogin = c => [empty('Sign in to your Supabase project first.'), row(btn('Open settings', () => { c.close(); call('settings'); }, 'main'))];
  const val = v => typeof v === 'number' ? v.toLocaleString(loc) : '–';

  W.supabase = { name: 'Supabase', about: 'Row counts for the tables you choose', tone: 3, size: 'mid', every: 60,
    reqs: w => (w.cfg.tables || []).flatMap(t => [[t.table, []], ...(t.time ? [[t.table, [[t.time, 'gte.' + midnight()]]]] : [])]),
    get(w, c) { const r = this.reqs(w), on = c.live.supa.signedIn; return fetched(w, on && r.length ? c.live.supa.email + JSON.stringify(w.cfg.tables) : '', () => call('supaCounts', this.reqs(w)), c, 300000); },
    rows(w, c) { const v = this.get(w, c).value; let i = 0; return (w.cfg.tables || []).map(t => ({ ...t, n: v ? v[i++] : null, today: t.time ? (v ? v[i++] : null) : undefined })); },
    face(w, c) { if (!c.live.supa.signedIn) return [icon('db'), sub('Sign in')]; const r = this.rows(w, c); if (!r.length) return [icon('db'), sub('Add a table')]; const g = this.get(w, c), a = r[0];
      return [h('div', { class: 'row' }, icon('db'), big(typeof a.n === 'number' ? short(a.n) : '–')), h('small', { class: 'cut' }, g.error || a.n?.error || (typeof a.today === 'number' && a.today ? `${a.table}, +${a.today} today` : a.table))]; },
    pop(el, w, c) {
      const out = h('div', { class: 'scroll' }), f = {}; el.append(out);
      const formEl = h('form', { class: 'stack', onsubmit: e => { e.preventDefault(); const table = f.table.value.trim(), time = f.time.value.trim(), list = w().cfg.tables || []; if (!table || list.some(t => t.table === table)) return f.table.select(); cfg(w(), { tables: [...list, { table, time }].slice(0, 8) }); f.table.value = f.time.value = ''; } },
        h('label', { class: 'stack' }, 'Table', f.table = h('input', { placeholder: 'pkt_driver', spellcheck: false })), h('label', { class: 'stack' }, 'Date column, to count new rows today (optional)', f.time = h('input', { placeholder: 'created_at', spellcheck: false })), h('button', { class: 'main' }, 'Add table'));
      el.append(formEl);
      return () => { const on = c.live.supa.signedIn; formEl.hidden = !on; if (!on) return out.replaceChildren(...needLogin(c)); const g = this.get(w(), c), r = this.rows(w(), c);
        out.replaceChildren(...(r.length ? r.map(t => h('div', { class: 'line' }, h('span', { class: 'grow cut' }, t.table, h('small', {}, t.n?.error || t.today?.error || (typeof t.today === 'number' ? `+${t.today.toLocaleString(loc)} today` : g.error || ''))), h('b', { class: 'num' }, g.busy && !g.value ? '…' : val(t.n)), ib('x', 'Remove ' + t.table, () => cfg(w(), { tables: w().cfg.tables.filter(q => q.table !== t.table) })))) : [empty('Add a table to watch its row count. Counts refresh every five minutes.')])); };
    } };

  // Parkito for developers: support tickets and reservations. Each entry is [label, table, filters].
  const nowIso = () => new Date().toISOString(), ahead = d => new Date(Date.now() + d * 864e5).toISOString();
  const CRM = [
    ['Tickets', [
      ['Open', 'pkt_support_tickets', () => [['status', 'eq.open']]],
      ['Open, critical or high', 'pkt_support_tickets', () => [['status', 'eq.open'], ['priority', 'in.(critical,high)']]],
      ['Open, technical or device', 'pkt_support_tickets', () => [['status', 'eq.open'], ['category', 'in.(technical,device)']]],
      ['New today', 'pkt_support_tickets', () => [['created_at', 'gte.' + midnight()]]],
      ['New, last 7 days', 'pkt_support_tickets', () => [['created_at', 'gte.' + ago(7)]]],
      ['Technical, last 7 days', 'pkt_support_tickets', () => [['category', 'eq.technical'], ['created_at', 'gte.' + ago(7)]]]]],
    ['Reservations', [
      ['Created today', 'pkt_reservations', () => [['created_at', 'gte.' + midnight()]]],
      ['Active right now', 'pkt_reservations', () => [['status', 'ilike.confirmed'], ['start_datetime', 'lte.' + nowIso()], ['end_datetime', 'gte.' + nowIso()]]],
      ['Starting in the next 24 hours', 'pkt_reservations', () => [['status', 'ilike.confirmed'], ['start_datetime', 'gte.' + nowIso()], ['start_datetime', 'lte.' + ahead(1)]]],
      ['Created, last 7 days', 'pkt_reservations', () => [['created_at', 'gte.' + ago(7)]]],
      ['Refunds, last 7 days', 'pkt_refunds', () => [['created_at', 'gte.' + ago(7)]]],
      ['Refunds with an error, last 30 days', 'pkt_refunds', () => [['processing_error', 'not.is.null'], ['created_at', 'gte.' + ago(30)]]],
      ['Service bookings today', 'srv_reservations', () => [['created_at', 'gte.' + midnight()]]]]]
  ];
  const CRMQ = CRM.flatMap(g => g[1]), BOOK = CRM[0][1].length;
  W.crm = { name: 'Parkito', about: 'Support tickets and reservations at a glance', tone: 0, size: 'tall', every: 60,
    get: (w, c) => fetched(w, c.live.supa.signedIn ? c.live.supa.email : '', () => call('supaCounts', CRMQ.map(q => [q[1], q[2]()])), c, 300000),
    face(w, c) { if (!c.live.supa.signedIn) return [icon('people'), sub('Sign in')]; const g = this.get(w, c), v = g.value; if (!v) return [icon('people'), sub(g.error || 'Loading…')];
      const n = x => typeof x === 'number' ? x : 0, book = w.cfg.headline === 'bookings', main = book ? v[BOOK] : v[0];
      return [h('div', { class: 'row' }, icon(book ? 'file' : 'people'), big(typeof main === 'number' ? short(main) : '–')), h('small', { class: 'cut' }, main?.error || (book ? 'bookings today' : n(v[1]) ? `tickets open, ${n(v[1])} urgent` : 'tickets open'))]; },
    pop(el, w, c) {
      const out = h('div', { class: 'scroll tall' }), pick = h('div', { class: 'seg' }); el.append(out, h('label', { class: 'hint' }, 'On the tile'), pick);
      return () => { pick.replaceChildren(...[['tickets', 'Open tickets'], ['bookings', 'Bookings today']].map(([k, t]) => h('button', { 'aria-pressed': String((w().cfg.headline || 'tickets') === k), onclick: () => cfg(w(), { headline: k }) }, t)));
        pick.hidden = pick.previousSibling.hidden = !c.live.supa.signedIn; if (!c.live.supa.signedIn) return out.replaceChildren(...needLogin(c)); const g = this.get(w(), c), v = g.value; if (!v) return out.replaceChildren(empty(g.error || 'Loading…'));
        let i = 0; const bad = v.find(x => x?.error);
        out.replaceChildren(...CRM.flatMap(([title, rows]) => [h('h4', {}, title), ...rows.map(q => h('div', { class: 'line tight' }, h('span', { class: 'grow' }, q[0]), h('b', { class: 'num' }, val(v[i++]))))]), h('p', { class: 'hint' }, bad ? bad.error : 'Refreshes every five minutes.')); }; } };

  W.divider = { name: 'Divider', about: 'A thin line to separate groups of tiles', tone: 5, size: 'low', noCard: true, face: () => [] };

  W.countdown = { name: 'Countdown', about: 'Days until a date', tone: 3, size: 'tall', every: 60,
    face: w => { if (!w.cfg.date) return [big('–'), sub('Pick a date')]; const a = new Date(); a.setHours(0, 0, 0, 0); const n = Math.round((new Date(w.cfg.date + 'T00:00') - a) / 864e5); return [big(String(Math.abs(n))), h('small', { class: 'cut' }, `${Math.abs(n) === 1 ? 'day' : 'days'} ${n < 0 ? 'since' : 'to'} ${w.cfg.label || 'the day'}`)]; },
    pop(el, w) { el.append(h('label', { class: 'stack' }, 'What is it?', h('input', { value: w().cfg.label || '', placeholder: 'Launch', onchange: e => cfg(w(), { label: e.target.value.trim() }) })), h('label', { class: 'stack' }, 'Date', h('input', { type: 'date', value: w().cfg.date || '', onchange: e => cfg(w(), { date: e.target.value }) }))); } };

  W.color = { name: 'Colour picker', about: 'Pick any colour on screen and copy it', tone: 5, size: 'low',
    face: (w, c) => { const k = c.state.data.colors; return [h('div', { class: 'row chips' }, (k.length ? k.slice(0, 3) : ['#007AFF', '#FF9F0A', '#FF453A']).map(x => h('i', { style: { background: x } }))), sub(k[0] || 'Pick a colour')]; },
    pop(el, w, c) { const list = h('div', { class: 'swatches' }), msg = h('p', { class: 'hint' }, 'Click a swatch to copy its hex code.'); const add = x => { call('copy', x); msg.textContent = x + ' copied'; data('colors', [x, ...c.state.data.colors.filter(y => y !== x)].slice(0, 24)); };
      el.append(btn('Pick from screen', async () => { await call('hold', true); try { add((await new EyeDropper().open()).sRGBHex.toUpperCase()); } catch {} call('hold', false); }, 'main'), list, msg); return () => list.replaceChildren(...c.state.data.colors.map(x => h('button', { style: { background: x }, title: x, 'aria-label': 'Copy ' + x, onclick: () => add(x) }))); } };

  globalThis.WIDGETS = W; globalThis.appCall = call;
})();
