const t = require('node:test'), a = require('node:assert'), fs = require('fs'), os = require('os'), path = require('path');
const { calc, convert } = require('../src/ui/lib'), mac = require('../src/mac'), net = require('../src/net'), { Store } = require('../src/store');
t('calc', () => { for (const [s, v] of [['2+3*4', 14], ['(120+35)*1.22', 189.1], ['-2^2', -4], ['2^3^2', 512], ['10%*50', 5], ['1,5+1', 2.5], ['0.1+0.2', .3]]) a.equal(calc(s), v, s); for (const s of ['2+', '1/0', 'alert(1)', '(2']) a.throws(() => calc(s)); });
t('units', () => { a.equal(convert('Temperature', 212, '°F', '°C'), 100); a.equal(convert('Length', 1, 'mi', 'km'), 1.609344); });
t('mac parsing', () => { a.deepEqual(mac.parseBattery("Now drawing from 'Battery Power'\n -InternalBattery-0 (id=1)\t83%; discharging; 4:10"), { pct: 83, charging: false }); a.deepEqual(mac.parseBattery('x 100%; charged; 0:00'), { pct: 100, charging: true });
  a.deepEqual(mac.parseVolume('output volume:44, input volume:50, alert volume:100, output muted:false'), { level: 44, muted: false }); a.equal(mac.parseVmStat('(page size of 16384 bytes)\nPages active:   10.\nPages wired down:  5.\nPages occupied by compressor: 1.', 1e9), 16 * 16384); });
t('json path', () => { a.equal(net.pick({ a: [{ b: '12.5' }] }, 'a[0].b'), 12.5); a.throws(() => net.pick({}, 'x.y')); });
t('calendar', () => { const ics = ['BEGIN:VCALENDAR', 'VERSION:2.0', 'BEGIN:VEVENT', 'UID:1', 'DTSTART:20260105T090000Z', 'DTEND:20260105T093000Z', 'RRULE:FREQ=WEEKLY', 'SUMMARY:Standup', 'END:VEVENT', 'BEGIN:VEVENT', 'UID:2', 'DTSTART:20260107T120000Z', 'DTEND:20260107T130000Z', 'SUMMARY:Lunch', 'END:VEVENT', 'BEGIN:VEVENT', 'UID:3', 'DTSTART:20250107T120000Z', 'DTEND:20250107T130000Z', 'SUMMARY:Old', 'END:VEVENT', 'END:VCALENDAR'].join('\r\n');
  const e = net.upcoming(ics, new Date('2026-01-05T00:00:00Z')); a.deepEqual(e.map(x => x.title), ['Standup', 'Lunch', 'Standup']); a.equal(e[2].start, Date.parse('2026-01-12T09:00:00Z')); a.equal(e[0].end - e[0].start, 18e5); });
t('store', () => { const f = path.join(fs.mkdtempSync(path.join(os.tmpdir(), 'm-')), 's.json'), s = new Store(f); s.set(['__proto__', 'x'], 1); a.equal({}.x, undefined); s.set(['nope'], 1); a.equal(s.state.nope, undefined); s.set(['data', 'note'], 'hi'); s.set(['widget', s.profile.widgets[0].id], { zones: ['Asia/Tokyo'] }); s.flush(); const r = new Store(f); a.equal(r.state.data.note, 'hi'); a.deepEqual(r.profile.widgets[0].cfg.zones, ['Asia/Tokyo']); fs.writeFileSync(f, '{bad'); a.ok(new Store(f).state.profiles.length); a.ok(fs.existsSync(f + '.damaged')); });
t('secrets', () => { a.ok(mac.isSecret('public.utf8-plain-text\norg.nspasteboard.ConcealedType')); a.ok(mac.isSecret(null)); a.ok(!mac.isSecret('public.utf8-plain-text')); });
t('supabase', async () => {
  const http = require('http'), { Supa } = require('../src/supa'); let refreshes = 0, live = 'A1';
  const srv = http.createServer((q, r) => { let b = ''; q.on('data', d => b += d); q.on('end', () => { const u = new URL(q.url, 'http://x'); const j = (c, o) => { r.writeHead(c, { 'content-type': 'application/json' }); r.end(JSON.stringify(o)); };
    if (q.headers.apikey !== 'pub') return j(401, { message: 'Invalid API key' });
    if (u.pathname === '/auth/v1/token') { const d = JSON.parse(b); if (u.searchParams.get('grant_type') === 'password') return d.password === 'right' ? j(200, { access_token: live, refresh_token: 'R1', expires_in: 3600 }) : j(400, { error_code: 'invalid_credentials', msg: 'Invalid login credentials' });
      if (d.refresh_token !== 'R' + (refreshes + 1)) return j(400, { msg: 'bad refresh' }); refreshes++; live = 'A' + (refreshes + 1); return j(200, { access_token: live, refresh_token: 'R' + (refreshes + 1), expires_in: 3600 }); }
    if (u.pathname === '/auth/v1/logout') return j(204, {});
    if (q.headers.authorization !== 'Bearer ' + live) return j(401, { message: 'JWT expired' });
    const tbl = decodeURIComponent(u.pathname.split('/').pop()); if (tbl === 'nope') return j(404, {});
    const n = tbl === 'bdr_leads' ? (u.searchParams.get('outcome') === 'is.null' ? 1118 : 1395) : 7; r.writeHead(200, { 'content-range': (q.headers.prefer === 'count=exact' ? '0-9/' : '0-9/*') + n }); r.end(); }); });
  await new Promise(r => srv.listen(0, '127.0.0.1', r)); const url = 'http://127.0.0.1:' + srv.address().port, dir = fs.mkdtempSync(path.join(os.tmpdir(), 's-'));
  const safe = { isEncryptionAvailable: () => true, encryptString: s => Buffer.from('enc:' + s), decryptString: b => String(b).slice(4) };
  try {
    a.throws(() => Supa.origin('http://evil.example')); a.equal(Supa.origin('https://abc.supabase.co/rest/v1'), 'https://abc.supabase.co');
    const s = new Supa(dir, safe); await a.rejects(s.signIn({ url, key: 'pub', email: 'o@x.it', password: 'wrong' }), /Wrong email or password/); a.equal(s.status().signedIn, false);
    await a.rejects(s.count('bdr_leads'), /Sign in/);
    a.equal((await s.signIn({ url, key: 'pub', email: 'o@x.it', password: 'right' })).signedIn, true);
    a.deepEqual(await s.counts([['bdr_leads', []], ['bdr_leads', [['outcome', 'is.null']]], ['pkt_phone-lead', []], ['nope', []], ['bad name', []]]), [1395, 1118, 7, { error: 'No table called nope' }, { error: 'That table name does not look right' }]);
    a.ok(!fs.readFileSync(path.join(dir, 'supabase.json'), 'utf8').includes('right')); a.equal(String(fs.readFileSync(path.join(dir, 'supabase.session'))), 'enc:R1');
    const s2 = new Supa(dir, safe); a.equal(s2.status().signedIn, true); a.equal(await s2.count('bdr_leads'), 1395); a.equal(refreshes, 1); a.equal(String(fs.readFileSync(path.join(dir, 'supabase.session'))), 'enc:R2');
    live = 'ROTATED'; s2.cache.clear(); const p = s2.count('x'); live = 'A2'; refreshes = 1; await p.catch(() => {}); // server-side expiry triggers one refresh and retry
    await s2.signOut(); a.equal(s2.status().signedIn, false); a.ok(!fs.existsSync(path.join(dir, 'supabase.session')));
    const s3 = new Supa(dir, { isEncryptionAvailable: () => false }); a.equal(s3.status().signedIn, false);
  } finally { srv.close(); }
});
t('most used', () => {
  a.equal(mac.parseFront('"Safari" ASN:0x0-0x1b01b:\n    bundleID="com.apple.Safari"\n    bundle path="/Applications/Safari.app"\n    executable path="/Applications/Safari.app/Contents/MacOS/Safari"'), '/Applications/Safari.app');
  a.equal(mac.parseFront('"LSBundlePath"="/System/Applications/Notes.app"'), '/System/Applications/Notes.app'); a.equal(mac.parseFront('nothing'), null);
  let u = mac.addUsage({ '2026-12-10': { '/A.app': 500 }, '2026-12-24': { '/A.app': 60 } }, '2026-12-25', { '/A.app': 5, '/B.app': 10 });
  a.deepEqual(u, { '2026-12-24': { '/A.app': 60 }, '2026-12-25': { '/A.app': 5, '/B.app': 10 } }); u = mac.addUsage(u, '2026-12-25', { '/B.app': 5 }); a.equal(u['2026-12-25']['/B.app'], 15);
  a.deepEqual(Object.keys(mac.addUsage(u, '2026-12-31', {})), ['2026-12-25', '2026-12-31']); a.deepEqual(Object.keys(mac.addUsage(u, '2027-1-1', {})), ['2027-1-1']);
});
t('full screen', () => { a.equal(mac.parseFs('fs=0'), false); a.equal(mac.parseFs('fs=1029'), true); a.equal(mac.parseFs('fs=5'), false); a.equal(mac.parseFs('fs=10'), true); a.equal(mac.parseFs('fs=2'), false); a.equal(mac.parseFs('noise'), null); });
