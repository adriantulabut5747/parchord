// The hero's six strings. Drag across them (or tap them, or press 1 to 6) and
// they ring; with sound on, each one plays its open note through a small
// plucked-string synth, the same Karplus-Strong idea the app's strum uses.
//
// Cheap on purpose: one canvas, drawn only while a string is still moving,
// and the sound is made once when it is first switched on.

interface Str {
  freq: number;
  name: string;
  width: number;
  wound: boolean;
  amp: number; // current swing in CSS px
  phase: number;
  at: number; // where it was plucked, 0..1 along the string
  t0: number;
  lit: number; // lavender glow, fades out
}

// Highest string on top, like a guitar lying face up with the neck to the left.
const STRINGS: Omit<Str, 'amp' | 'phase' | 'at' | 't0' | 'lit'>[] = [
  { freq: 329.63, name: 'high E', width: 1, wound: false },
  { freq: 246.94, name: 'B', width: 1.2, wound: false },
  { freq: 196.0, name: 'G', width: 1.5, wound: false },
  { freq: 146.83, name: 'D', width: 1.9, wound: true },
  { freq: 110.0, name: 'A', width: 2.3, wound: true },
  { freq: 82.41, name: 'low E', width: 2.8, wound: true },
];

export function mountStrings(root: HTMLElement) {
  const canvas = root.querySelector<HTMLCanvasElement>('[data-strings]')!;
  const hum = root.querySelector<SVGElement>('[data-hum]');
  const caption = root.querySelector<HTMLElement>('[data-caption]');
  const toggle = root.querySelector<HTMLButtonElement>('[data-sound]');
  const perch = root.querySelector<HTMLElement>('.hum-perch');
  const ctx = canvas.getContext('2d')!;
  const reduced = matchMedia('(prefers-reduced-motion: reduce)').matches;

  const strings: Str[] = STRINGS.map((s) => ({ ...s, amp: 0, phase: 0, at: 0.5, t0: 0, lit: 0 }));
  let w = 0, h = 0, dpr = 1, top = 0, gap = 14, sag = 10, slope = 0;
  let running = false;
  let last: { x: number; y: number; t: number } | null = null;
  const recent: { i: number; t: number }[] = [];

  // Where string i crosses x, in CSS px. A slight slope and sag, like wires.
  const yAt = (i: number, x: number) => {
    const u = x / w;
    return top + i * gap + slope * (u - 0.5) + sag * 4 * u * (1 - u);
  };

  function resize() {
    const r = canvas.getBoundingClientRect();
    w = r.width; h = r.height;
    dpr = Math.min(devicePixelRatio || 1, 2);
    canvas.width = Math.round(w * dpr);
    canvas.height = Math.round(h * dpr);
    gap = Math.max(12, Math.min(18, h * 0.022));
    top = h * 0.5 - gap * 2.5;
    sag = Math.min(18, w * 0.012);
    slope = -Math.min(26, w * 0.016);
    placeHum();
    draw(performance.now());
  }

  // Sit Hum on the top string, wherever it crosses under Hum's middle.
  function placeHum() {
    if (!perch) return;
    const cr = canvas.getBoundingClientRect();
    const pr = perch.getBoundingClientRect();
    if (!pr.width) return;
    const cx = pr.left - cr.left + pr.width / 2;
    perch.style.top = `${Math.round(yAt(0, cx) - pr.height * 0.86)}px`;
    perch.classList.add('placed');
  }

  function draw(now: number) {
    ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
    ctx.clearRect(0, 0, w, h);
    let moving = false;
    for (let i = 0; i < strings.length; i++) {
      const s = strings[i];
      const t = (now - s.t0) / 1000;
      const decay = Math.exp(-t * (s.wound ? 1.6 : 2.2));
      const a = s.amp * decay;
      const glow = s.lit * Math.exp(-t * 1.4);
      if (a > 0.08 || glow > 0.02) moving = true;
      // Visible wobble well below the real pitch, so the eye reads it as a
      // ringing string and not a blur. Lower strings wobble slower.
      const wob = Math.sin(t * (14 + s.freq * 0.05) * Math.PI * 2 + s.phase);
      ctx.beginPath();
      const steps = 48;
      for (let k = 0; k <= steps; k++) {
        const x = (k / steps) * w;
        const u = k / steps;
        // A plucked string bends most where it was plucked.
        const shape = u < s.at ? u / s.at : (1 - u) / (1 - s.at);
        const y = yAt(i, x) + (reduced ? 0 : a * shape * wob);
        if (k === 0) ctx.moveTo(x, y); else ctx.lineTo(x, y);
      }
      const base = s.wound ? [205, 178, 150] : [214, 217, 232];
      const mix = (c: number, d: number) => Math.round(c + (d - c) * Math.min(1, glow));
      ctx.strokeStyle = `rgba(${mix(base[0], 195)},${mix(base[1], 202)},${mix(base[2], 255)},${0.42 + 0.5 * Math.min(1, glow + a / 8)})`;
      ctx.lineWidth = s.width;
      ctx.shadowColor = glow > 0.02 ? `rgba(155,140,255,${0.8 * glow})` : 'transparent';
      ctx.shadowBlur = glow > 0.02 ? 12 * glow : 0;
      ctx.stroke();
    }
    ctx.shadowBlur = 0;
    if (moving && !reduced) {
      if (!running) { running = true; }
      requestAnimationFrame(draw);
    } else running = false;
  }

  function kick() { if (!running) { running = true; requestAnimationFrame(draw); } }

  // ---- Sound -----------------------------------------------------------
  let audio: AudioContext | null = null;
  let buffers: AudioBuffer[] = [];
  let soundOn = false;

  function makeBuffers(ac: AudioContext) {
    const sr = ac.sampleRate;
    return strings.map((s) => {
      const len = Math.floor(sr * 1.8);
      const buf = ac.createBuffer(1, len, sr);
      const out = buf.getChannelData(0);
      const n = Math.round(sr / s.freq);
      const ring = new Float32Array(n);
      let seed = (s.freq * 1000) | 0;
      for (let k = 0; k < n; k++) {
        seed = (seed * 1664525 + 1013904223) | 0;
        ring[k] = ((seed >>> 8) / 16777216) * 2 - 1;
      }
      // Soften the first burst a little so it sounds like a finger, not a pick.
      for (let k = 1; k < n; k++) ring[k] = 0.6 * ring[k] + 0.4 * ring[k - 1];
      const damp = s.wound ? 0.4965 : 0.4975;
      let p = 0;
      for (let k = 0; k < len; k++) {
        const nx = (p + 1) % n;
        const v = damp * (ring[p] + ring[nx]);
        out[k] = ring[p] * 0.5;
        ring[p] = v;
        p = nx;
      }
      // Short fade in and out so nothing clicks.
      for (let k = 0; k < 64; k++) out[k] *= k / 64;
      for (let k = 0; k < 2000; k++) out[len - 1 - k] *= k / 2000;
      return buf;
    });
  }

  function play(i: number, force: number) {
    if (!soundOn || !audio) return;
    const src = audio.createBufferSource();
    src.buffer = buffers[i];
    const g = audio.createGain();
    g.gain.value = 0.18 + 0.32 * force;
    src.connect(g).connect(audio.destination);
    src.start();
  }

  toggle?.addEventListener('click', async () => {
    soundOn = !soundOn;
    toggle.setAttribute('aria-pressed', String(soundOn));
    toggle.querySelector('[data-label]')!.textContent = soundOn ? 'Sound on' : 'Sound off';
    if (soundOn) {
      if (!audio) {
        audio = new AudioContext();
        buffers = makeBuffers(audio);
      }
      await audio.resume();
      // A quick strum, low to high, so you know it works.
      for (let k = 5; k >= 0; k--) setTimeout(() => pluck(k, 0.55, 0.5), (5 - k) * 45);
    }
  });

  // ---- Hum and the caption ----------------------------------------------
  let moodTimer = 0;
  function mood(m: string, ms: number, text?: string) {
    if (!hum) return;
    hum.dataset.mood = m;
    if (text && caption) caption.textContent = text;
    clearTimeout(moodTimer);
    moodTimer = window.setTimeout(() => {
      hum.dataset.mood = 'calm';
    }, ms);
  }

  function pluck(i: number, force: number, at: number) {
    const s = strings[i];
    s.amp = 3 + 9 * force;
    s.at = Math.min(0.92, Math.max(0.08, at));
    s.phase = Math.random() * Math.PI * 2;
    s.t0 = performance.now();
    s.lit = 0.35 + 0.65 * force;
    play(i, force);
    kick();

    const now = performance.now();
    recent.push({ i, t: now });
    while (recent.length && now - recent[0].t > 1100) recent.shift();
    // All six strings in a row, either way: a strum. Hum loves a strum.
    const seen = recent.slice(-6).map((r) => r.i);
    const isStrum = seen.length === 6 && new Set(seen).size === 6 &&
      (seen.every((v, k) => k === 0 || v === seen[k - 1] - 1) || seen.every((v, k) => k === 0 || v === seen[k - 1] + 1));
    if (isStrum) {
      recent.length = 0;
      mood('happy', 2600, 'All six. Hum is happy.');
    } else if (force > 0.85) {
      mood('sharp', 900, `That ${s.name} rang out.`);
    } else {
      mood('listening', 1400, `${s.name[0].toUpperCase()}${s.name.slice(1)} string.`);
    }
  }

  // ---- Input -------------------------------------------------------------
  function local(e: PointerEvent) {
    const r = canvas.getBoundingClientRect();
    return { x: e.clientX - r.left, y: e.clientY - r.top, t: e.timeStamp };
  }

  function crossings(a: { x: number; y: number; t: number }, b: { x: number; y: number; t: number }) {
    const dt = Math.max(1, b.t - a.t);
    const speed = Math.hypot(b.x - a.x, b.y - a.y) / dt; // px per ms
    const force = Math.min(1, speed / 2.2);
    for (let i = 0; i < strings.length; i++) {
      const ya = a.y - yAt(i, a.x);
      const yb = b.y - yAt(i, b.x);
      if (ya === 0 || ya * yb < 0) {
        const f = ya / (ya - yb);
        const x = a.x + (b.x - a.x) * f;
        if (performance.now() - strings[i].t0 > 70) pluck(i, Math.max(0.15, force), x / w);
      }
    }
  }

  const area = canvas.parentElement!;
  area.addEventListener('pointermove', (e) => {
    const p = local(e);
    if (last && p.t - last.t < 120) crossings(last, p);
    last = p;
  });
  area.addEventListener('pointerleave', () => { last = null; });
  area.addEventListener('pointerdown', (e) => {
    const p = local(e);
    last = p;
    // A tap near a string plucks the nearest one.
    let best = -1, bestD = 22;
    for (let i = 0; i < strings.length; i++) {
      const d = Math.abs(p.y - yAt(i, p.x));
      if (d < bestD) { bestD = d; best = i; }
    }
    if (best >= 0) pluck(best, 0.6, p.x / w);
  });

  // Keys 1 to 6 pluck strings 1 to 6 (string 1 is the high E), while the
  // strings are on screen.
  let inView = true;
  new IntersectionObserver(([en]) => { inView = en.isIntersecting; }).observe(canvas);
  document.addEventListener('keydown', (e) => {
    if (!inView || e.repeat || e.metaKey || e.ctrlKey || e.altKey) return;
    if (e.target instanceof HTMLElement && e.target.closest('input, textarea, select')) return;
    const n = Number(e.key);
    if (n >= 1 && n <= 6) { pluck(n - 1, 0.6, 0.35 + Math.random() * 0.3); }
  });

  new ResizeObserver(resize).observe(canvas);
  resize();
}
