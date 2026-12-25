// The only network calls Mensola makes. Each one exists because a widget the person added needs it.
const ical = require('node-ical');
const cache = new Map();
async function get(url, { json = true, ttl = 600000 } = {}) {
  const u = new URL(url); if (!/^https?:$/.test(u.protocol)) throw new Error('Only web addresses work here');
  const hit = cache.get(url); if (hit && Date.now() - hit.at < ttl) return hit.body;
  const r = await fetch(url, { headers: { 'User-Agent': 'Mensola' }, signal: AbortSignal.timeout(12000) });
  if (!r.ok) throw new Error(r.status === 404 ? 'Not found' : r.status === 403 || r.status === 429 ? 'Limit reached, try later' : `The site answered ${r.status}`);
  const body = json ? await r.json() : await r.text(); cache.set(url, { at: Date.now(), body }); return body;
}
const cities = async q => ((await get(`https://geocoding-api.open-meteo.com/v1/search?count=5&name=${encodeURIComponent(q)}`)).results || [])
  .map(c => ({ name: c.name, area: [c.admin1, c.country].filter(Boolean).join(', '), lat: c.latitude, lon: c.longitude }));
async function weather({ lat, lon }) {
  const d = await get(`https://api.open-meteo.com/v1/forecast?latitude=${+lat}&longitude=${+lon}&current=temperature_2m,weather_code,wind_speed_10m,is_day&daily=weather_code,temperature_2m_max,temperature_2m_min,precipitation_probability_max&timezone=auto&forecast_days=5`);
  return { temp: d.current.temperature_2m, code: d.current.weather_code, wind: d.current.wind_speed_10m, day: !!d.current.is_day,
    days: d.daily.time.map((t, i) => ({ date: t, code: d.daily.weather_code[i], hi: d.daily.temperature_2m_max[i], lo: d.daily.temperature_2m_min[i], rain: d.daily.precipitation_probability_max[i] })) };
}
const rates = async () => { const d = await get('https://api.frankfurter.dev/v1/latest?base=EUR', { ttl: 6 * 3600e3 }); return { date: d.date, rates: { EUR: 1, ...d.rates } }; };
async function github(repo) {
  if (!/^[\w.-]+\/[\w.-]+$/.test(repo)) throw new Error('Write it as owner/repository');
  const d = await get(`https://api.github.com/repos/${repo}`);
  return { name: d.full_name, stars: d.stargazers_count, forks: d.forks_count, issues: d.open_issues_count, pushed: d.pushed_at, url: d.html_url };
}
function pick(obj, dotted) {
  let v = obj; for (const k of String(dotted || '').split(/[.[\]]+/).filter(Boolean)) { if (v == null) break; v = v[k]; }
  if (typeof v === 'string' && v.trim() !== '' && Number.isFinite(+v)) v = +v;
  if (typeof v !== 'number') throw new Error('No number found at that path'); return v;
}
const number = async ({ url, path }) => pick(await get(url, { ttl: 240000 }), path);
function upcoming(text, from = new Date(), days = 14) {
  const to = new Date(+from + days * 864e5), out = [];
  for (const e of Object.values(ical.sync.parseICS(text))) {
    if (!e || e.type !== 'VEVENT' || !e.start || e.status === 'CANCELLED') continue;
    const allDay = e.datetype === 'date', len = e.end ? e.end - e.start : 0;
    if (e.rrule) for (const o of ical.expandRecurringEvent(e, { from: new Date(+from - len), to })) out.push({ title: String(o.summary?.val ?? o.summary ?? 'Untitled'), start: +o.start, end: +o.end, allDay });
    else out.push({ title: String(e.summary?.val ?? e.summary ?? 'Untitled'), start: +e.start, end: +e.start + len, allDay });
  }
  return out.filter(e => e.end >= +from && e.start < +to).sort((a, b) => a.start - b.start).slice(0, 40);
}
const events = async url => upcoming(await get(url.replace(/^webcal:/, 'https:'), { json: false, ttl: 300000 }));
module.exports = { cities, weather, rates, github, number, events, pick, upcoming };
