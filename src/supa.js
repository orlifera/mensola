// Supabase connection shared by the Supabase and Parkito CRM widgets.
// Signs in as the person, so row level security decides what they see. The password is never stored;
// the refresh token is kept encrypted with the macOS keychain when that is available.
const fs = require('fs'), path = require('path');
const say = (r, j) => j && (j.error_code === 'invalid_credentials' ? 'Wrong email or password' : j.msg || j.error_description || j.message) || `Supabase answered ${r.status}`;

class Supa {
  constructor(dir, safe) {
    this.cfgFile = path.join(dir, 'supabase.json'); this.keyFile = path.join(dir, 'supabase.session'); this.safe = safe;
    this.cfg = null; this.refresh = null; this.access = null; this.exp = 0; this.busy = null; this.cache = new Map();
    try { this.cfg = JSON.parse(fs.readFileSync(this.cfgFile, 'utf8')); } catch {}
    try { if (this.cfg && this.canKeep()) this.refresh = safe.decryptString(fs.readFileSync(this.keyFile)); } catch {}
  }
  canKeep() { try { return !!this.safe && this.safe.isEncryptionAvailable(); } catch { return false; } }
  status() { return { url: this.cfg?.url || '', key: this.cfg?.key || '', email: this.cfg?.email || '', signedIn: !!this.refresh, kept: this.canKeep() }; }
  static origin(url) {
    let u; try { u = new URL(String(url).trim()); } catch { throw new Error('That project address does not look right'); }
    if (u.protocol !== 'https:' && !(u.protocol === 'http:' && ['127.0.0.1', 'localhost'].includes(u.hostname))) throw new Error('The project address must start with https://');
    return u.origin;
  }
  async post(pathname, body, bearer) {
    const r = await fetch(this.cfg.url + pathname, { method: 'POST', signal: AbortSignal.timeout(12000), headers: { apikey: this.cfg.key, 'Content-Type': 'application/json', ...(bearer ? { Authorization: 'Bearer ' + bearer } : {}) }, body: JSON.stringify(body) });
    let j = null; try { j = await r.json(); } catch {}
    if (!r.ok) { const e = new Error(say(r, j)); e.status = r.status; throw e; } return j;
  }
  take(j) {
    if (!j || !j.access_token || !j.refresh_token) throw new Error('Supabase did not return a session');
    this.access = j.access_token; this.refresh = j.refresh_token; this.exp = Date.now() + (j.expires_in || 3600) * 1000; this.cache.clear();
    if (this.canKeep()) try { fs.writeFileSync(this.keyFile, this.safe.encryptString(this.refresh), { mode: 0o600 }); } catch {}
  }
  async signIn({ url, key, email, password }) {
    key = String(key || '').trim(); email = String(email || '').trim();
    if (!key || /\s/.test(key)) throw new Error('Paste the publishable key'); if (!email || !password) throw new Error('Enter your email and password');
    const before = this.cfg; this.cfg = { url: Supa.origin(url), key, email };
    try { this.take(await this.post('/auth/v1/token?grant_type=password', { email, password: String(password) })); } catch (e) { this.cfg = before; throw e; }
    fs.mkdirSync(path.dirname(this.cfgFile), { recursive: true }); fs.writeFileSync(this.cfgFile, JSON.stringify(this.cfg), { mode: 0o600 });
    return this.status();
  }
  async signOut() {
    const t = this.access; this.access = this.refresh = null; this.exp = 0; this.cache.clear();
    try { fs.rmSync(this.keyFile, { force: true }); } catch {}
    if (t && this.cfg) try { await this.post('/auth/v1/logout?scope=local', {}, t); } catch {}
    return this.status();
  }
  async token() {
    if (!this.cfg || !this.refresh) throw new Error('Sign in to Supabase in Settings');
    if (this.access && Date.now() < this.exp - 60000) return this.access;
    this.busy ||= this.post('/auth/v1/token?grant_type=refresh_token', { refresh_token: this.refresh }).then(j => this.take(j), e => {
      if (e.status === 400 || e.status === 401) { this.refresh = this.access = null; try { fs.rmSync(this.keyFile, { force: true }); } catch {} throw new Error('Signed out. Sign in again in Settings'); } throw e;
    }).finally(() => { this.busy = null; });
    await this.busy; return this.access;
  }
  // filters: [[column, 'eq.value'], ...] in PostgREST syntax
  async count(table, filters = [], retry = true) {
    if (typeof table !== 'string' || !/^[\w-]{1,63}$/.test(table)) throw new Error('That table name does not look right');
    const q = new URLSearchParams({ select: '*' });
    for (const [c, v] of filters) { if (!/^\w{1,63}$/.test(c) || typeof v !== 'string') throw new Error('Bad filter'); q.append(c, v); }
    const url = `${this.cfg?.url}/rest/v1/${encodeURIComponent(table)}?${q}`, hit = this.cache.get(url);
    if (hit && Date.now() - hit.at < 60000) return hit.n;
    const token = await this.token();
    const r = await fetch(url, { method: 'HEAD', signal: AbortSignal.timeout(15000), headers: { apikey: this.cfg.key, Authorization: 'Bearer ' + token, Prefer: 'count=exact' } });
    if (r.status === 401 && retry) { this.exp = 0; return this.count(table, filters, false); }
    if (r.status === 404) throw new Error(`No table called ${table}`);
    if (!r.ok) throw new Error(r.status === 400 ? `Check the column names for ${table}` : r.status === 401 || r.status === 403 ? `No access to ${table}` : `Supabase answered ${r.status}`);
    const n = +(/\/(\d+)$/.exec(r.headers.get('content-range') || '') || [])[1];
    if (!Number.isFinite(n)) throw new Error('Supabase did not return a count');
    this.cache.set(url, { at: Date.now(), n }); return n;
  }
  // One answer per request: a number, or { error } so one bad table does not blank the rest.
  counts(list) { return Promise.all(list.slice(0, 24).map(([t, f]) => this.count(t, f).catch(e => ({ error: e.name === 'TimeoutError' || e.message === 'fetch failed' ? 'No connection' : e.message })))); }
}
module.exports = { Supa };
