(async function () {
  const { h, icon, paint } = L, W = WIDGETS, root = document.documentElement, $ = id => document.getElementById(id);
  const shelf = $('shelf'), tiles = $('tiles'), card = $('card');
  const ctx = { state: await appCall('state'), live: { clips: await appCall('clips'), system: null, media: null, supa: await appCall('supa'), awake: await appCall('awake') }, redraw: () => { queued ||= requestAnimationFrame(draw); }, close };
  let queued = 0, open = null, update = null, order = '';
  const widget = id => ctx.state.profiles.flatMap(p => p.widgets).find(w => w.id === id);
  const list = () => (ctx.state.profiles.find(p => p.id === ctx.state.active) || ctx.state.profiles[0]).widgets.filter(w => W[w.type]);
  const nodes = new Map();

  // Drag a tile onto another to move it. File drops on a tile still go to that widget.
  const TILE = 'application/x-mensola-tile'; let dragging = null;
  const sideways = () => ['left', 'right'].includes(ctx.state.edge);
  const after = (el, e) => { const r = el.getBoundingClientRect(); return sideways() ? e.clientY > r.top + r.height / 2 : e.clientX > r.left + r.width / 2; };
  const unmark = el => el.classList.remove('over', 'before', 'after');
  function make(w) {
    const d = W[w.type], el = h('div', { role: d.noCard ? 'separator' : 'button', tabIndex: d.noCard ? -1 : 0, draggable: true, class: `tile t-${w.type}${d.wide ? ' wide' : ''}${w.type === 'topapps' ? ' t-launcher' : ''}`, 'aria-label': d.name, style: { '--bg': `var(--t${d.tone})`, '--fg': `var(--i${d.tone})`, '--ac': `var(--a${d.tone})` },
      onclick: () => d.noCard ? close() : open === w.id ? close() : show(w.id), onkeydown: e => { if (e.target === el && (e.key === 'Enter' || e.key === ' ')) { e.preventDefault(); el.click(); } },
      oncontextmenu: e => { e.preventDefault(); e.stopPropagation(); app.call('context', w.id); } });
    el.ondragstart = e => { e.dataTransfer.setData(TILE, w.id); e.dataTransfer.effectAllowed = 'move'; dragging = w.id; close(); requestAnimationFrame(() => el.classList.add('drag')); };
    el.ondragend = () => { dragging = null; el.classList.remove('drag'); for (const n of nodes.values()) unmark(n); };
    el.ondragover = e => {
      if ([...e.dataTransfer.types].includes(TILE)) { if (dragging === w.id) return; e.preventDefault(); e.dataTransfer.dropEffect = 'move'; const a = after(el, e); el.classList.toggle('after', a); el.classList.toggle('before', !a); }
      else if (d.drop) { e.preventDefault(); el.classList.add('over'); }
    };
    el.ondragleave = e => { if (!el.contains(e.relatedTarget)) unmark(el); };
    el.ondrop = e => {
      e.preventDefault(); const id = e.dataTransfer.getData(TILE), a = after(el, e); unmark(el);
      if (id) { if (id !== w.id) { const rest = list().map(x => x.id).filter(x => x !== id); app.call('arrange', id, rest.indexOf(w.id) + (a ? 1 : 0)); } }
      else if (d.drop) { const f = [...e.dataTransfer.files].map(app.pathFor).filter(Boolean); if (f.length) d.drop(widget(w.id), f, ctx); }
    };
    return el;
  }
  function draw() {
    queued = 0; const s = ctx.state, ws = list();
    paint(root, s.theme); root.style.setProperty('--s', s.size); root.dataset.edge = s.edge; root.dataset.align = s.align;
    const o = ws.map(w => w.id).join();
    if (o !== order || !tiles.children.length) {
      order = o; for (const id of [...nodes.keys()]) if (!ws.some(w => w.id === id)) nodes.delete(id);
      tiles.replaceChildren(...(ws.length ? ws.map(w => { if (!nodes.has(w.id)) nodes.set(w.id, make(w)); return nodes.get(w.id); }) : [h('button', { class: 'tile bare', onclick: () => app.call('settings') }, icon('plus'), h('span', {}, 'Add widgets'))]));
      if (open && !ws.some(w => w.id === open)) close();
    }
    for (const w of ws) face(w); if (update) update(); measure();
  }
  function face(w) { const el = nodes.get(w.id); if (el) { el.dataset.size = w.size || 'regular'; el.replaceChildren(...W[w.type].face(w, ctx).filter(Boolean)); } }
  // The window hugs the shelf. Heights are reserved for the hover lift, so it never resizes under the pointer.
  let sent = '', room = null;
  function measure() {
    const side = ['left', 'right'].includes(ctx.state.edge), em = 10 * ctx.state.size; let z;
    if (side) z = { w: 24 + 11.2 * em + 2, h: 24 + tiles.scrollHeight + 2 };
    else { let w = 24 + 1.2 * em + 2; for (const t of tiles.children) w += t.offsetWidth + .6 * em; z = { w: w - .6 * em + 1, h: 24 + 7.8 * em + 2 }; }
    if (room) { shelf.style.maxWidth = room.width + 'px'; shelf.style.maxHeight = room.height + 'px'; }
    if (!side) shelf.style.width = Math.min(z.w, room ? room.width : z.w) + 'px'; else shelf.style.width = '';
    const k = [z.w, z.h].join(); if (k !== sent) { sent = k; app.size(z); }
  }
  async function show(id) {
    const w = widget(id), d = W[w.type]; hideCard(); open = id;
    await app.pop(true); await new Promise(r => { let n = 0; const wait = () => (Math.max(innerWidth, innerHeight) > 510 && innerHeight > 200) || n++ > 20 ? r() : requestAnimationFrame(wait); wait(); });
    if (open !== id) return;
    const body = h('div', { class: 'body' }); card.style.setProperty('--bg', `var(--t${d.tone})`); card.style.setProperty('--fg', `var(--i${d.tone})`); card.style.setProperty('--ac', `var(--a${d.tone})`);
    card.setAttribute('role', 'dialog'); card.setAttribute('aria-label', d.name);
    card.replaceChildren(h('header', {}, h('h2', {}, d.name), h('button', { class: 'ib', 'aria-label': 'Close', onclick: close }, icon('x'))), body);
    update = d.pop(body, () => widget(id) || w, ctx) || null; if (update) update();
    nodes.get(id).classList.add('on'); card.hidden = false; seat(); (body.querySelector('input:not([type=checkbox],[type=range]),textarea') || card.querySelector('button')).focus();
  }
  function seat() {
    if (!open || card.hidden) return; const t = nodes.get(open).getBoundingClientRect(), s = shelf.getBoundingClientRect(), e = ctx.state.edge, cw = 312, ch = card.offsetHeight;
    const clamp = (v, a, b) => Math.max(a, Math.min(b, v)); card.style.inset = 'auto';
    if (e === 'bottom' || e === 'top') { card.style.left = clamp(t.left + t.width / 2 - cw / 2, 12, innerWidth - cw - 12) + 'px'; card.style[e] = s.height - 4 + 'px'; }
    else { card.style.top = clamp(t.top + t.height / 2 - ch / 2, 12, innerHeight - ch - 12) + 'px'; card.style[e] = s.width - 4 + 'px'; }
  }
  new ResizeObserver(seat).observe(card);
  function hideCard() { if (open) nodes.get(open)?.classList.remove('on'); card.hidden = true; card.replaceChildren(); update = null; }
  function close() { if (!open) return; hideCard(); open = null; app.pop(false); }

  addEventListener('keydown', e => { if (e.key === 'Escape') close(); });
  addEventListener('mousedown', e => { if (open && !e.target.closest('#card,.tile')) close(); });
  addEventListener('resize', seat);
  addEventListener('contextmenu', e => { if (!e.target.closest('input,textarea,.tile')) { e.preventDefault(); app.call('context', null); } });
  for (const t of ['dragover', 'drop']) addEventListener(t, e => e.preventDefault());
  tiles.addEventListener('wheel', e => { if (tiles.scrollWidth > tiles.clientWidth && !e.deltaX) tiles.scrollLeft += e.deltaY; }, { passive: true });
  app.on('state', s => { ctx.state = s; ctx.redraw(); }); app.on('close', close); app.on('slide', v => root.toggleAttribute('data-away', v));
  app.on('info', i => { room = i.room; ctx.redraw(); });
  matchMedia('(prefers-color-scheme: dark)').addEventListener('change', ctx.redraw);
  for (const k of ['system', 'media', 'clips', 'supa']) app.on(k, v => { ctx.live[k] = v; ctx.redraw(); });
  let n = 0; setInterval(() => { n++; for (const w of list()) if (W[w.type].every && n % W[w.type].every === 0) { face(w); if (open === w.id && update) update(); } }, 1000);
  draw(); document.fonts.ready.then(ctx.redraw);
})();
