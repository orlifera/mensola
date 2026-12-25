// Settings and widget data. One JSON file in the app's own data folder, nothing leaves the Mac.
const fs = require('fs'), path = require('path'), crypto = require('crypto');
const uid = () => crypto.randomBytes(5).toString('hex');
const w = (type, cfg = {}) => ({ id: uid(), type, cfg });
const today = () => { const d = new Date(); return `${d.getFullYear()}-${d.getMonth() + 1}-${d.getDate()}`; };

function defaults() {
  const apps = ['/System/Library/CoreServices/Finder.app', '/System/Applications/Notes.app', '/System/Applications/Mail.app', '/Applications/Safari.app']
    .map(p => ({ kind: 'path', target: p, name: path.basename(p, '.app') }));
  const day = { id: uid(), name: 'Everyday', widgets: [w('clock', { zones: [] }), w('weather'), w('launcher', { items: apps }), w('topapps'), w('todos'), w('focus'), w('media'), w('files'), w('system')] };
  const work = { id: uid(), name: 'Work', widgets: [w('clock', { zones: ['America/New_York'] }), w('calendar'), w('launcher', { items: apps.slice(0, 1) }), w('supabase'), w('crm'), w('github'), w('clipboard'), w('calc'), w('controls')] };
  return {
    version: 1, theme: 'system', size: 1, edge: 'bottom', align: 'center', display: 'primary', autohide: false, fullscreenHide: true,
    active: day.id, profiles: [day, work],
    data: { usage: {}, todos: [], note: '', files: [], colors: [], focus: { minutes: 25, left: 25 * 60, running: false, endsAt: 0, done: 0, day: today() }, water: { goal: 8, glasses: 0, every: 0, day: today(), last: 0 } }
  };
}

const ROOTS = new Set(['theme', 'size', 'edge', 'align', 'display', 'autohide', 'fullscreenHide', 'active', 'profiles', 'data']);

class Store {
  constructor(file) {
    this.file = file; this.state = defaults(); this.timer = null; this.listeners = [];
    try {
      const saved = JSON.parse(fs.readFileSync(file, 'utf8'));
      if (saved && Array.isArray(saved.profiles) && saved.profiles.length) this.state = { ...this.state, ...saved, data: { ...this.state.data, ...saved.data } };
    } catch (e) {
      if (e.code !== 'ENOENT') { try { fs.copyFileSync(file, file + '.damaged'); } catch {} }
    }
    if (!this.state.profiles.some(p => p.id === this.state.active)) this.state.active = this.state.profiles[0].id;
  }
  get profile() { return this.state.profiles.find(p => p.id === this.state.active) || this.state.profiles[0]; }
  widget(id) { for (const p of this.state.profiles) { const x = p.widgets.find(v => v.id === id); if (x) return x; } }
  uses(type) { return this.profile.widgets.some(v => v.type === type); }
  set(keys, value) {
    if (!Array.isArray(keys) || !keys.length || keys.some(k => typeof k !== 'string' || ['__proto__', 'constructor', 'prototype'].includes(k))) return;
    if (keys[0] === 'widget') { const x = this.widget(keys[1]); if (!x) return; x.cfg = { ...x.cfg, ...value }; }
    else {
      if (!ROOTS.has(keys[0])) return;
      let o = this.state; for (const k of keys.slice(0, -1)) { if (typeof o[k] !== 'object' || !o[k]) return; o = o[k]; }
      o[keys.at(-1)] = value;
    }
    this.changed();
  }
  changed() { this.listeners.forEach(f => f(this.state)); clearTimeout(this.timer); this.timer = setTimeout(() => this.flush(), 400); }
  flush() {
    clearTimeout(this.timer);
    fs.mkdirSync(path.dirname(this.file), { recursive: true });
    fs.writeFileSync(this.file + '.tmp', JSON.stringify(this.state, null, 1), { mode: 0o600 });
    fs.renameSync(this.file + '.tmp', this.file);
  }
}
module.exports = { Store, defaults, uid, today, w };
