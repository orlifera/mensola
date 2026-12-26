const { app, BrowserWindow, powerMonitor, safeStorage, Tray, Menu, screen, ipcMain, shell, dialog, clipboard, nativeImage, globalShortcut, Notification, powerSaveBlocker, session } = require('electron');
const path = require('path'), fs = require('fs'), { pathToFileURL } = require('url');
const { Store, today, uid } = require('./store'), mac = require('./mac'), net = require('./net'), { Supa } = require('./supa');
if (process.env.MENSOLA_DATA) app.setPath('userData', process.env.MENSOLA_DATA);
if (!app.requestSingleInstanceLock()) app.quit();

const PAD = 12, POP = 520, UI = path.join(__dirname, 'ui');
let store, supa, tray, settings, awake = null, clips = [], hiddenByUser = false, fullscreen = false, watcher = { stop() {}, info: () => ({}) };
const shelves = new Map(); // display id -> { win, size, open, away, leftAt }

const web = { preload: path.join(__dirname, 'preload.js'), contextIsolation: true, sandbox: true, nodeIntegration: false };
const targets = () => {
  const all = screen.getAllDisplays(), want = store.state.display;
  return want === 'all' ? all : [all.find(d => String(d.id) === want) || screen.getPrimaryDisplay()];
};
function place(s, display) {
  const a = display.workArea, { edge, align } = store.state, side = edge === 'left' || edge === 'right';
  let w = Math.min(s.size.w, a.width), h = Math.min(s.size.h, a.height);
  if (s.open) { if (side) { w = Math.min(a.width, w + POP); h = a.height; } else { w = a.width; h = Math.min(a.height, h + POP); } }
  const along = (start, room, len) => Math.round(start + (align === 'start' ? 0 : align === 'end' ? room - len : (room - len) / 2));
  const x = side ? (edge === 'left' ? a.x : a.x + a.width - w) : along(a.x, a.width, w);
  const y = side ? along(a.y, a.height, h) : (edge === 'top' ? a.y : a.y + a.height - h);
  s.win.setBounds({ x, y, width: Math.round(w), height: Math.round(h) });
}
function sync() {
  const list = targets(), keep = new Set(list.map(d => d.id));
  for (const [id, s] of shelves) if (!keep.has(id)) { shelves.delete(id); s.win.destroy(); }
  for (const d of list) {
    let s = shelves.get(d.id);
    if (!s) {
      const win = new BrowserWindow({ width: 400, height: 120, show: false, frame: false, transparent: true, resizable: false, movable: false, minimizable: false, maximizable: false, fullscreenable: false,
        skipTaskbar: true, hasShadow: false, alwaysOnTop: true, acceptFirstMouse: true, enableLargerThanScreen: true, roundedCorners: false, ...(mac.isMac ? { type: 'panel' } : {}), webPreferences: web });
      s = { win, size: { w: 400, h: 120 }, open: false, away: false, leftAt: 0 }; shelves.set(d.id, s);
      pin(win); win.on('show', () => pin(win));
      win.loadFile(path.join(UI, 'shelf.html'));
      win.on('blur', () => { if (s.open && !s.hold) win.webContents.send('close'); });
      win.once('ready-to-show', () => { if (!hiddenNow()) win.showInactive(); });
    }
    s.display = d; place(s, d);
  }
  info();
}
const info = () => {
  for (const s of shelves.values()) s.win.webContents.send('info', { room: s.display.workArea });
};
const shelfOf = wc => [...shelves.values()].find(s => s.win.webContents === wc);
const all = (ch, v) => BrowserWindow.getAllWindows().forEach(w => w.webContents.send(ch, v));

// The shelf is out of sight when the person hid it, or while an app is in full screen.
const hiddenNow = () => hiddenByUser || (fullscreen && store.state.fullscreenHide !== false);
// Keep the shelf on every Space and above normal windows. Re-applied on each show, because macOS can drop it.
// It also joins full screen Spaces; the full screen watcher is what hides it there.
function pin(win) {
  try { win.setAlwaysOnTop(true, 'floating'); if (mac.isMac) win.setVisibleOnAllWorkspaces(true, { visibleOnFullScreen: true, skipTransformProcessType: true }); } catch {}
}
function refresh() {
  for (const s of shelves.values()) {
    if (hiddenNow()) { if (s.open) s.win.webContents.send('close'); s.win.hide(); }
    else if (!s.away && !s.win.isVisible()) { s.win.showInactive(); pin(s.win); }
  }
}
function setFullscreen(v) { if (v !== fullscreen) { fullscreen = v; refresh(); } }
function toggle(show = hiddenByUser) { hiddenByUser = !show; refresh(); menu(); }
function openSettings() {
  if (settings) { settings.show(); settings.focus(); return; }
  settings = new BrowserWindow({ width: 860, height: 640, minWidth: 700, minHeight: 480, title: 'Mensola settings', webPreferences: web });
  settings.setMenuBarVisibility(false); settings.loadFile(path.join(UI, 'settings.html')); settings.on('closed', () => { settings = null; }); app.focus({ steal: true });
}
function menu() {
  if (!tray) return;
  tray.setContextMenu(Menu.buildFromTemplate([
    { label: hiddenByUser ? 'Show shelf' : 'Hide shelf', accelerator: 'Control+Alt+M', click: () => toggle() }, { type: 'separator' },
    ...store.state.profiles.map(p => ({ label: p.name, type: 'radio', checked: p.id === store.state.active, click: () => store.set(['active'], p.id) })),
    { type: 'separator' }, { label: 'Settings…', click: openSettings }, { label: 'Quit Mensola', click: () => app.quit() }]));
}

const icons = new Map();
async function icon(p) {
  if (icons.has(p)) return icons.get(p);
  let img = null;
  try { img = await nativeImage.createThumbnailFromPath(p, { width: 128, height: 128 }); } catch {}
  if (!img || img.isEmpty()) try { img = await app.getFileIcon(p, { size: 'normal' }); } catch {}
  const url = img && !img.isEmpty() ? img.toDataURL() : null; icons.set(p, url); return url;
}
const web_ok = u => { try { return /^(https?|mailto):$/.test(new URL(u).protocol); } catch { return false; } };
const describe = p => { try { return { path: p, name: path.basename(p, '.app'), size: fs.statSync(p).isDirectory() ? null : fs.statSync(p).size }; } catch { return null; } };

const api = {
  state: () => store.state, clips: () => clips, icon,
  displays: () => screen.getAllDisplays().map((d, i) => ({ id: String(d.id), label: d.label || `Display ${i + 1}` })),
  open: async t => { if (typeof t !== 'string') return false; if (web_ok(t)) { await shell.openExternal(t); return true; } return path.isAbsolute(t) ? !(await shell.openPath(t)) : false; },
  reveal: p => shell.showItemInFolder(p), describe: list => list.map(describe).filter(Boolean),
  choose: async function () {
    const s = shelfOf(this.sender); if (s) s.hold = true; app.focus({ steal: true });
    const r = await dialog.showOpenDialog({ title: 'Add to the shelf', buttonLabel: 'Add', defaultPath: mac.isMac ? '/Applications' : undefined, properties: ['openFile', 'openDirectory', 'multiSelections'] });
    if (s) { s.hold = false; s.win.focus(); } return r.filePaths.map(describe).filter(Boolean);
  },
  hold: function (v) { const s = shelfOf(this.sender); if (s) s.hold = !!v; },
  copy: async t => { await clipboard.writeText(String(t)); }, clearUsage: () => { pendingUse = {}; store.set(['data', 'usage'], {}); }, clearClips: () => { clips = []; all('clips', clips); },
  cities: net.cities, weather: net.weather, rates: net.rates, github: net.github, number: net.number, events: net.events,
  media: mac.mediaDo, volume: mac.volume, setVolume: mac.setVolume, darkMode: mac.darkMode, displayOff: mac.displayOff, screenshot: mac.screenshot,
  awake: v => { if (v === true && awake === null) awake = powerSaveBlocker.start('prevent-display-sleep'); if (v === false && awake !== null) { powerSaveBlocker.stop(awake); awake = null; } return awake !== null; },
  login: v => { if (typeof v === 'boolean' && app.isPackaged) app.setLoginItemSettings({ openAtLogin: v }); return app.getLoginItemSettings().openAtLogin; },
  supa: () => supa.status(), supaCounts: list => supa.counts(list),
  supaSignIn: async c => { const r = await supa.signIn(c); all('supa', r); return r; },
  supaSignOut: async () => { const r = await supa.signOut(); all('supa', r); return r; },
  arrange: (id, to) => {
    const list = store.profile.widgets, i = list.findIndex(w => w.id === id); if (i < 0 || !Number.isInteger(to)) return;
    const c = [...list], [x] = c.splice(i, 1); c.splice(Math.max(0, Math.min(c.length, to)), 0, x); store.profile.widgets = c; store.changed();
  },
  look: (id, size) => { const w = store.widget(id); if (w && ['compact', 'regular', 'wide'].includes(size)) { w.size = size; store.changed(); } },
  diag: async () => {
    const f = watcher.info(), front = await mac.frontApp().catch(() => null), lines = [
      `Mensola ${app.getVersion()} · Electron ${process.versions.electron} · macOS ${process.getSystemVersion()} · ${process.arch}`,
      `settings: edge ${store.state.edge}, display ${store.state.display}, slide away ${store.state.autohide}, hide in full screen ${store.state.fullscreenHide !== false}`,
      `dock icon hidden: ${app.dock ? !app.dock.isVisible() : 'n/a'} · hidden by me: ${hiddenByUser} · full screen now: ${fullscreen}`,
      `full screen helper: running ${f.running}, starts ${f.starts}, last "${f.raw}" ${f.at ? Math.round((Date.now() - f.at) / 1000) + 's ago' : 'never'}, error: ${f.error || 'none'}`,
      `front app: ${front || 'not detected'}`,
      ...screen.getAllDisplays().map((d, i) => `display ${i + 1}: ${JSON.stringify(d.bounds)} work ${JSON.stringify(d.workArea)}`),
      ...[...shelves.values()].map((s, i) => `shelf ${i + 1}: ${JSON.stringify(s.win.getBounds())} visible ${s.win.isVisible()} allSpaces ${s.win.isVisibleOnAllWorkspaces()} onTop ${s.win.isAlwaysOnTop()} away ${s.away}`)];
    return lines.join('\n');
  },
  settings: openSettings, uid, version: () => app.getVersion(),
  context: function (id) {
    const list = store.profile.widgets, i = list.findIndex(w => w.id === id);
    const move = n => { const c = [...list], [x] = c.splice(i, 1); c.splice(i + n, 0, x); store.profile.widgets = c; store.changed(); };
    Menu.buildFromTemplate([...(i < 0 ? [] : [
      { label: 'Move back', enabled: i > 0, click: () => move(-1) }, { label: 'Move forward', enabled: i < list.length - 1, click: () => move(1) },
      { label: 'Size', submenu: [['compact', 'Compact'], ['regular', 'Regular'], ['wide', 'Wide']].map(([v, label]) => ({ label, type: 'radio', checked: (list[i].size || 'regular') === v, click: () => api.look(id, v) })) },
      { label: 'Remove from shelf', click: () => { store.profile.widgets = list.filter(w => w.id !== id); store.changed(); } }, { type: 'separator' }]),
      { label: 'Add widgets…', click: openSettings }, { label: 'Hide shelf', click: () => toggle(false) }, { label: 'Quit Mensola', click: () => app.quit() }]).popup({ window: BrowserWindow.fromWebContents(this.sender) });
  }
};
const trusted = e => e.senderFrame && e.senderFrame.url.startsWith(pathToFileURL(UI).href);

function wire() {
  ipcMain.handle('call', async (e, name, ...a) => {
    if (!trusted(e) || !Object.hasOwn(api, name)) throw new Error('Unknown request');
    try { return { ok: await api[name].apply(e, a) }; } catch (err) { return { error: err.name === 'TimeoutError' || err.message === 'fetch failed' ? 'No connection' : err.message }; }
  });
  ipcMain.on('set', (e, k, v) => { if (trusted(e)) store.set(k, v); });
  ipcMain.on('size', (e, z) => { const s = shelfOf(e.sender); if (s && z.w > 0 && z.h > 0) { s.size = { w: Math.ceil(z.w), h: Math.ceil(z.h) }; place(s, s.display); } });
  ipcMain.handle('pop', (e, open) => { const s = shelfOf(e.sender); if (!s) return; s.open = !!open; place(s, s.display); if (open) s.win.focus(); });
  ipcMain.on('drag', async (e, p) => {
    if (!store.state.data.files.includes(p) || !fs.existsSync(p)) return;
    let img = nativeImage.createFromDataURL(await icon(p) || ''); if (img.isEmpty()) img = nativeImage.createFromPath(path.join(__dirname, '../assets/icon.png'));
    e.sender.startDrag({ file: p, icon: img.resize({ width: 48 }) });
  });
}
const notify = (title, body) => { if (Notification.isSupported()) new Notification({ title, body }).show(); };

let pendingUse = {};
function saveUse() {
  if (!Object.keys(pendingUse).length) return;
  store.state.data.usage = mac.addUsage(store.state.data.usage, today(), pendingUse); pendingUse = {}; store.changed();
}
function clocks() {
  const D = () => store.state.data;
  setInterval(() => { // focus timer and water
    const f = D().focus, h = D().water; let dirty = false;
    if (f.day !== today()) { f.day = today(); f.done = 0; dirty = true; }
    if (h.day !== today()) { h.day = today(); h.glasses = 0; dirty = true; }
    if (f.running && Date.now() >= f.endsAt) { f.running = false; f.left = f.minutes * 60; f.done++; dirty = true; notify('Focus session finished', `${f.minutes} minutes done. Time for a break.`); }
    const hr = new Date().getHours();
    if (h.every && store.uses('water') && h.glasses < h.goal && hr >= 9 && hr < 21 && Date.now() - h.last > h.every * 60000) { if (h.last) notify('Time for some water', `${h.glasses} of ${h.goal} glasses today.`); h.last = Date.now(); dirty = true; }
    if (dirty) store.changed();
  }, 1000);
  let prev = null, reading = false;
  setInterval(async () => { // clipboard history lives in memory only, and skips what password managers mark as secret
    if (reading || !store.uses('clipboard')) return; reading = true;
    try {
      const t = await clipboard.readText(), first = prev === null;
      if (t === prev) return; prev = t || '';
      if (first || !t || t.length > 20000 || await mac.clipIsSecret()) return;
      clips = [t, ...clips.filter(c => c !== t)].slice(0, 30); all('clips', clips);
    } catch {} finally { reading = false; }
  }, 800);
  // Most used apps: every 5 s, credit the app in front, unless the Mac is idle. Saved once a minute.
  const self = process.execPath.split('.app/')[0] + '.app';
  setInterval(async () => {
    if (!store.state.profiles.some(p => p.widgets.some(w => w.type === 'topapps')) || powerMonitor.getSystemIdleTime() > 120) return;
    const p = await mac.frontApp(); if (!p || p === self || /\/(loginwindow|ScreenSaverEngine)\.app$/.test(p)) return;
    pendingUse[p] = (pendingUse[p] || 0) + 5;
  }, 5000);
  setInterval(saveUse, 60000);
  const poll = async (type, ms, f) => { for (;;) { if (store.uses(type) && !hiddenByUser) try { all(type, await f()); } catch {} await new Promise(r => setTimeout(r, ms)); } };
  poll('system', 2500, mac.system); poll('media', 4000, mac.media);
  setInterval(() => { // slide away
    if (hiddenNow()) return; const p = screen.getCursorScreenPoint(), edge = store.state.edge;
    for (const s of shelves.values()) {
      const b = s.win.getBounds(), d = s.display.bounds, inX = p.x >= b.x && p.x <= b.x + b.width, inY = p.y >= b.y && p.y <= b.y + b.height;
      if (!store.state.autohide) { if (s.away) { s.away = false; s.win.showInactive(); s.win.webContents.send('slide', false); } continue; }
      if (s.away) {
        const hit = edge === 'bottom' ? inX && p.y >= d.y + d.height - 2 && p.y <= d.y + d.height : edge === 'top' ? inX && p.y <= d.y + 1 && p.y >= d.y : edge === 'left' ? inY && p.x <= d.x + 1 && p.x >= d.x : inY && p.x >= d.x + d.width - 2 && p.x <= d.x + d.width;
        if (hit) { s.away = false; s.leftAt = Date.now() + 600; s.win.showInactive(); s.win.webContents.send('slide', false); }
      } else if (s.open || s.hold || (inX && inY)) s.leftAt = Date.now();
      else if (Date.now() - s.leftAt > 900) { s.away = true; s.win.webContents.send('slide', true); setTimeout(() => { if (s.away && !s.win.isDestroyed()) s.win.hide(); }, 260); }
    }
  }, 120);
}

app.on('web-contents-created', (_, wc) => { wc.setWindowOpenHandler(() => ({ action: 'deny' })); wc.on('will-navigate', e => e.preventDefault()); });
app.on('window-all-closed', () => {});
app.on('second-instance', openSettings);
app.on('before-quit', () => { if (store) { saveUse(); store.flush(); } });
app.whenReady().then(() => {
  store = new Store(path.join(app.getPath('userData'), 'mensola.json'));
  supa = new Supa(app.getPath('userData'), safeStorage);
  session.defaultSession.setPermissionRequestHandler((_, p, cb) => cb(false));
  wire(); Menu.setApplicationMenu(Menu.buildFromTemplate([{ role: 'appMenu' }, { role: 'editMenu' }, { role: 'windowMenu' }]));
  let layout = ''; const key = s => [s.display, s.edge, s.align, s.size].join();
  store.listeners.push(s => { all('state', s); menu(); refresh(); if (key(s) !== layout) { layout = key(s); sync(); } });
  layout = key(store.state);
  const img = nativeImage.createFromPath(path.join(__dirname, '../assets/trayTemplate.png')); img.setTemplateImage(true);
  tray = new Tray(img); tray.setToolTip('Mensola'); menu(); sync(); clocks();
  for (const ev of ['display-added', 'display-removed', 'display-metrics-changed']) screen.on(ev, sync);
  if (app.dock) app.dock.hide();
  watcher = mac.watchFullscreen(setFullscreen);
  globalShortcut.register('Control+Alt+M', () => toggle());
  if (process.env.MENSOLA_TEST) require(process.env.MENSOLA_TEST)({ setFullscreen, store, supa, shelves, openSettings, app, getSettings: () => settings });
});
app.on('will-quit', () => { watcher.stop(); globalShortcut.unregisterAll(); });
