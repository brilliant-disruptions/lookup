// LookUp home: small, dependency-free motion. Everything here is decoration; the page reads without it.
(() => {
  const still = matchMedia('(prefers-reduced-motion: reduce)').matches;
  const $ = (s, r = document) => r.querySelector(s);
  const $$ = (s, r = document) => [...r.querySelectorAll(s)];

  // Split text into words so they can come into focus (h1) or light up (statement).
  const words = (el) => {
    const parts = el.textContent.trim().split(/\s+/);
    el.setAttribute('aria-label', parts.join(' '));
    el.textContent = '';
    return parts.map((w, i) => {
      const s = document.createElement('span');
      s.className = 'w'; s.textContent = w; s.style.setProperty('--i', i); s.setAttribute('aria-hidden', 'true');
      el.append(s, ' ');
      return s;
    });
  };
  $$('.words').forEach(words);

  // Nav gains its bar and button once the hero's words are behind you.
  const nav = $('#nav');
  const onNav = () => nav.classList.toggle('scrolled', scrollY > 24);
  addEventListener('scroll', onNav, { passive: true }); onNav();

  // Reveal on scroll.
  const seen = new IntersectionObserver((es) => es.forEach((e) => {
    if (e.isIntersecting) { e.target.classList.add('in'); seen.unobserve(e.target); }
  }), { rootMargin: '0px 0px -12% 0px', threshold: 0.12 });
  $$('[data-reveal]').forEach((el) => seen.observe(el));

  // How it works: the step crossing the middle of the screen picks the phone's screen.
  const steps = $$('#steps .step'), screens = $$('#how-screen > *'), vid = $('#pip-video');
  const show = (n) => {
    steps.forEach((s, i) => s.classList.toggle('on', i === n));
    screens.forEach((s, i) => s.classList.toggle('on', i === n));
    if (vid && !still) { screens[n] === vid ? vid.play().catch(() => {}) : vid.pause(); }
  };
  if (steps.length) {
    const mid = new IntersectionObserver((es) => es.forEach((e) => {
      if (e.isIntersecting) show(+e.target.dataset.step);
    }), { rootMargin: '-50% 0px -50% 0px' });
    steps.forEach((s) => mid.observe(s));
  }

  // Pip watches the pointer and squishes when poked.
  const pips = $$('.pip');
  if (!still) {
    addEventListener('pointermove', (e) => {
      for (const p of pips) {
        const r = p.getBoundingClientRect();
        if (r.bottom < -200 || r.top > innerHeight + 200) continue;
        const dx = e.clientX - (r.left + r.width / 2), dy = e.clientY - (r.top + r.height / 2);
        const d = Math.hypot(dx, dy) || 1, reach = r.width * 0.075 * Math.min(1, d / 160);
        p.style.setProperty('--ex', (dx / d * reach).toFixed(1) + 'px');
        p.style.setProperty('--ey', (dy / d * reach).toFixed(1) + 'px');
      }
    }, { passive: true });
  }
  pips.forEach((p) => p.addEventListener('click', () => {
    p.classList.add('poked');
    setTimeout(() => p.classList.remove('poked'), 110);
  }));

  // The Lock Screen shows your own time: the alert is for right now.
  const now = new Date();
  try {
    $('#lock-clock').textContent = now.toLocaleTimeString([], { hour: 'numeric', minute: '2-digit' }).replace(/\s?[AP]M/i, '');
    $('#lock-date').textContent = now.toLocaleDateString([], { weekday: 'long', month: 'long', day: 'numeric' });
  } catch (_) { /* keep the written ones */ }

  // Hero: Pip flies the pass, lands by the phone, and the alert arrives.
  const stage = $('#stage'), hp = $('#hero-pip'), note = $('#note');
  const REST = 0.62;
  let geo = null, at = 0;
  const point = (t) => {
    const { p0, p1, p2 } = geo, u = 1 - t;
    return [u * u * p0[0] + 2 * u * t * p1[0] + t * t * p2[0], u * u * p0[1] + 2 * u * t * p1[1] + t * t * p2[1]];
  };
  const place = (t) => {
    at = t;
    const [x, y] = point(t);
    hp.style.transform = `translate(${x.toFixed(1)}px, ${y.toFixed(1)}px)`;
    // Dashes behind Pip are "flown": the mask's own length is the whole curve, so t is close enough by eye.
    $('#arc-mask').style.strokeDashoffset = (1 - t * 1.04).toFixed(3);
  };
  const lay = () => {
    const w = stage.clientWidth, h = stage.clientHeight;
    geo = { p0: [-30, h * 0.72], p1: [w * 0.55, -h * 0.34], p2: [w + 30, h * 0.44] };
    const d = `M${geo.p0} Q${geo.p1} ${geo.p2}`;
    ['#arc-ahead', '#arc-trail', '#arc-mask'].forEach((id) => $(id).setAttribute('d', d));
    place(at);
  };
  const land = () => { hp.classList.add('landed'); note.classList.add('in'); };
  if (stage && hp) {
    lay(); addEventListener('resize', lay);
    hp.classList.add('out');
    if (still) { place(REST); note.classList.add('in'); }
    else {
      const t0 = performance.now() + 1100, dur = 2600;
      const fly = (ts) => {
        const k = Math.min(1, Math.max(0, (ts - t0) / dur));
        place(REST * (1 - Math.pow(1 - k, 3)));
        if (k < 1) requestAnimationFrame(fly); else land();
      };
      requestAnimationFrame(fly);
    }
  }

  // A few stars, the same ones each visit.
  const sky = $('.stars');
  if (sky) {
    const draw = () => {
      const dpr = Math.min(2, devicePixelRatio || 1), w = sky.clientWidth, h = sky.clientHeight;
      sky.width = w * dpr; sky.height = h * dpr;
      const c = sky.getContext('2d'); c.scale(dpr, dpr);
      let s = 20261020; const rnd = () => (s = (s * 1664525 + 1013904223) >>> 0) / 4294967296;
      const n = Math.round(w * h / 9000);
      for (let i = 0; i < n; i++) {
        const x = rnd() * w, y = rnd() * h * 0.92, big = rnd() > 0.93;
        c.globalAlpha = (big ? 0.9 : 0.25 + rnd() * 0.4) * (1 - y / h * 0.7);
        c.fillStyle = '#F4F6FA';
        c.beginPath(); c.arc(x, y, big ? 1.3 : 0.7, 0, 7); c.fill();
      }
    };
    draw(); addEventListener('resize', draw);
  }
})();
