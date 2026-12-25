// Shared helpers: DOM builder, icons, themes, calculator.
(function (root) {
  const SVG = 'http://www.w3.org/2000/svg';
  function h(tag, props, ...kids) {
    const el = document.createElement(tag);
    for (const [k, v] of Object.entries(props || {})) {
      if (v == null || v === false) continue;
      if (k.startsWith('on')) el.addEventListener(k.slice(2), v);
      else if (k === 'class') el.className = v; else if (k === 'style') for (const s in v) s.startsWith('--') ? el.style.setProperty(s, v[s]) : (el.style[s] = v[s]);
      else if (k in el && k !== 'list') el[k] = v; else el.setAttribute(k, v);
    }
    el.append(...kids.flat(9).filter(x => x != null && x !== false)); return el;
  }
  const P = {
    db: 'M4 6c0-1.700 3.600-3 8-3s8 1.300 8 3-3.600 3-8 3-8-1.300-8-3zM4 6v6c0 1.700 3.600 3 8 3s8-1.300 8-3V6M4 12v6c0 1.700 3.600 3 8 3s8-1.300 8-3v-6',
    people: 'M9 11a3.500 3.500 0 1 0 0-7 3.500 3.500 0 0 0 0 7zM2.500 20a6.500 6.500 0 0 1 13 0M16 4.500a3.500 3.500 0 0 1 0 6.500M18 14.500a6 6 0 0 1 3.500 5.500',
    plus: 'M12 5v14M5 12h14', x: 'M6 6l12 12M18 6L6 18', play: 'M8 5l11 7-11 7z', pause: 'M8 5v14M16 5v14', next: 'M6 5l9 7-9 7zM18 5v14', prev: 'M18 5l-9 7 9 7zM6 5v14',
    check: 'M5 13l4 4L19 7', up: 'M6 15l6-6 6 6', down: 'M6 9l6 6 6-6', drop: 'M12 3c4 5 6 8 6 11a6 6 0 0 1-12 0c0-3 2-6 6-11z', file: 'M7 3h7l4 4v14H7zM14 3v4h4', folder: 'M3 6h6l2 2h10v11H3z',
    link: 'M10 14a4 4 0 0 0 6 0l3-3a4 4 0 0 0-6-6l-1 1M14 10a4 4 0 0 0-6 0l-3 3a4 4 0 0 0 6 6l1-1', star: 'M12 3l2.7 5.8 6.3.7-4.700 4.300 1.300 6.200L12 16.900 6.400 20l1.300-6.200L3 9.500l6.300-.7z',
    clip: 'M8 5H5v16h14V5h-3M9 3h6v4H9z', sun: 'M12 8a4 4 0 1 0 0 8 4 4 0 0 0 0-8M12 2v2M12 20v2M2 12h2M20 12h2M5 5l1.500 1.500M17.500 17.500L19 19M19 5l-1.500 1.500M6.500 17.500L5 19', moon: 'M19 14A8 8 0 0 1 10 5a8 8 0 1 0 9 9z',
    cloud: 'M7 18h10a4 4 0 0 0 0-8 6 6 0 0 0-11.500 1.500A3.300 3.300 0 0 0 7 18z', rain: 'M7 14h10a4 4 0 0 0 0-8A6 6 0 0 0 5.500 7.500 3.300 3.300 0 0 0 7 14zM8 17l-1 3M12.500 17l-1 3M17 17l-1 3', snow: 'M7 14h10a4 4 0 0 0 0-8A6 6 0 0 0 5.500 7.500 3.300 3.300 0 0 0 7 14zM8 18v.1M12 20v.1M16 18v.1', storm: 'M7 13h10a4 4 0 0 0 0-8A6 6 0 0 0 5.500 6.500 3.300 3.300 0 0 0 7 13zM12 13l-2 4h4l-2 4', fog: 'M5 8h14M3 12h18M6 16h12',
    speaker: 'M4 9v6h4l5 4V5L8 9zM17 9a4 4 0 0 1 0 6', cup: 'M5 8h12v6a5 5 0 0 1-5 5h-2a5 5 0 0 1-5-5zM17 10h2a2 2 0 0 1 0 5h-2M9 3v2M13 3v2', shot: 'M4 8V4h4M16 4h4v4M20 16v4h-4M8 20H4v-4M9 12h6M12 9v6', gear: 'M4 7h10M18 7h2M4 17h2M10 17h10M14 5v4M8 15v4', power: 'M12 3v9M7 6a8 8 0 1 0 10 0', note: 'M5 4h14v10l-6 6H5zM13 20v-6h6'
  };
  function icon(name, size) {
    const s = document.createElementNS(SVG, 'svg'); s.setAttribute('viewBox', '0 0 24 24'); s.setAttribute('class', 'ic'); s.setAttribute('aria-hidden', 'true'); if (size) { s.style.width = s.style.height = size; }
    const p = document.createElementNS(SVG, 'path'); p.setAttribute('d', P[name] || P.x); s.append(p); return s;
  }
  // tones: six [tile background, tile text, accent] triples. Apple platform colours, light and dark.
  const card = (bg, fg, ac) => ac.map(c => [bg, fg, c]);
  const THEMES = {
    system: { name: 'System', auto: true },
    light: { name: 'Light', bar: 'rgba(236,236,240,.8)', edge: 'rgba(0,0,0,.1)', panel: '#F5F5F7', ink: '#1C1C1E', accent: '#0066DD', tones: card('#FFFFFF', '#1C1C1E', ['#007AFF', '#F08C00', '#FF3B30', '#28A745', '#5856D6', '#6E6E73']) },
    dark: { name: 'Dark', dark: true, bar: 'rgba(30,30,32,.8)', edge: 'rgba(255,255,255,.14)', panel: '#1C1C1E', ink: '#F2F2F7', accent: '#4DA3FF', tones: card('#2C2C2E', '#F2F2F7', ['#0A84FF', '#FF9F0A', '#FF453A', '#30D158', '#7D7AFF', '#98989D']) },
    vivid: { name: 'Vivid', dark: true, bar: 'rgba(30,30,32,.8)', edge: 'rgba(255,255,255,.14)', panel: '#1C1C1E', ink: '#F2F2F7', accent: '#4DA3FF',
      tones: [['#0A6CFF', '#FFFFFF', '#FFFFFF'], ['#FFB020', '#2B1A00', '#2B1A00'], ['#FF5A4F', '#2A0300', '#2A0300'], ['#30C760', '#04260F', '#04260F'], ['#5E5CE6', '#FFFFFF', '#FFFFFF'], ['#3A3A3C', '#FFFFFF', '#FFFFFF']] }
  };
  const prefersDark = () => typeof matchMedia === 'function' && matchMedia('(prefers-color-scheme: dark)').matches;
  const theme = id => { const t = THEMES[id] || THEMES.system; return t.auto ? THEMES[prefersDark() ? 'dark' : 'light'] : t; };
  function paint(el, id) {
    const t = theme(id); for (const k of ['bar', 'edge', 'panel', 'ink', 'accent']) el.style.setProperty('--' + k, t[k]);
    el.style.colorScheme = t.dark ? 'dark' : 'light'; el.toggleAttribute('data-dark', !!t.dark);
    t.tones.forEach((p, i) => { el.style.setProperty(`--t${i}`, p[0]); el.style.setProperty(`--i${i}`, p[1]); el.style.setProperty(`--a${i}`, p[2]); }); return t;
  }

  // Small arithmetic parser: + - * / ^ % ( ) and decimals.
  function calc(src) {
    const s = String(src).replace(/[×x]/g, '*').replace(/÷/g, '/').replace(/−/g, '-').replace(/,/g, '.').replace(/\s+/g, ''); let i = 0;
    const fail = () => { throw new Error('Check the sum'); };
    const num = () => { const m = /^(\d+\.?\d*|\.\d+)(e[+-]?\d+)?/i.exec(s.slice(i)); if (!m) fail(); i += m[0].length; return +m[0]; };
    const atom = () => { let v; if (s[i] === '(') { i++; v = sum(); if (s[i++] !== ')') fail(); } else v = num(); while (s[i] === '%') { i++; v /= 100; } return v; };
    const power = () => { const b = atom(); if (s[i] === '^') { i++; return b ** unary(); } return b; };
    const unary = () => s[i] === '-' ? (i++, -unary()) : s[i] === '+' ? (i++, unary()) : power();
    const product = () => { let v = unary(); while (s[i] === '*' || s[i] === '/') v = s[i++] === '*' ? v * unary() : v / unary(); return v; };
    const sum = () => { let v = product(); while (s[i] === '+' || s[i] === '-') v = s[i++] === '+' ? v + product() : v - product(); return v; };
    if (!s) fail(); const v = sum(); if (i < s.length) fail(); if (!Number.isFinite(v)) throw new Error('Not a number'); return +v.toPrecision(12);
  }
  const UNITS = {
    Length: { m: 1, km: 1000, cm: .01, mm: .001, in: .0254, ft: .3048, yd: .9144, mi: 1609.344 }, Weight: { kg: 1, g: .001, lb: .45359237, oz: .028349523125, t: 1000 },
    Volume: { l: 1, ml: .001, 'US gal': 3.785411784, 'US cup': .2365882365, 'US fl oz': .0295735295625 }, Data: { MB: 1, KB: .001, GB: 1000, TB: 1e6, MiB: 1.048576, GiB: 1073.741824 }, Temperature: { '°C': 1, '°F': 1, K: 1 }
  };
  function convert(group, v, a, b) {
    if (group === 'Temperature') { const c = a === '°F' ? (v - 32) / 1.8 : a === 'K' ? v - 273.15 : v; return b === '°F' ? c * 1.8 + 32 : b === 'K' ? c + 273.15 : c; }
    return v * UNITS[group][a] / UNITS[group][b];
  }
  const L = { h, icon, THEMES, theme, paint, calc, UNITS, convert };
  if (typeof module !== 'undefined') module.exports = L; else root.L = L;
})(globalThis);
