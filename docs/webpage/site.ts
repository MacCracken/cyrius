// The website's script. TypeScript, compiled by cyrius itself:
//   cycc --emit-js site.ts > site.js
// seed.js, loaded before it on the front page, holds bootstrap/asm in base64.

type Glaze = [number, number, number];

document.documentElement.classList.add("js");

// ── colour for cyrius source ─────────────────────────────────────────────────

const KEYWORDS = new Set(("if elif else while do for in switch case default match break continue return fn var " +
  "const struct enum trait impl dyn mod use asm pub public private shared object stack defer secret async await " +
  "union loop true false syscall sizeof include").split(" "));
const TYPES = new Set(("i64 i32 i16 i8 u64 u32 u16 u8 u128 f64 f32 bool cstring Str Vec Result Option " +
  "f64v2 f64v4 f32v4 f32v8 i32v4").split(" "));
const TOKEN = /(#(?:derive|assert|ref|bounds|ifdef|endif|else|inline)\b)|(#.*)|("(?:\\.|[^"\\])*")|(\b(?:0x[0-9A-Fa-f_]+|\d[\d_.]*\d|\d)\b)|([A-Za-z_]\w*)/g;

function paint(code: HTMLElement): void {
  const text: string = code.textContent || "";
  const parts = document.createDocumentFragment();
  let at = 0;
  for (const m of text.matchAll(TOKEN)) {
    const word: string = m[0];
    let kind = "";
    if (m[1]) { kind = "d"; }
    else if (m[2]) { kind = "c"; }
    else if (m[3]) { kind = "s"; }
    else if (m[4]) { kind = "n"; }
    else if (KEYWORDS.has(word)) { kind = "k"; }
    else if (TYPES.has(word)) { kind = "t"; }
    if (kind === "") { continue; }
    parts.append(text.slice(at, m.index));
    const span = document.createElement("span");
    span.className = kind;
    span.textContent = word;
    parts.append(span);
    at = m.index + word.length;
  }
  parts.append(text.slice(at));
  code.replaceChildren(parts);
}

for (const code of document.querySelectorAll<HTMLElement>("code.cyr")) { paint(code); }

// ── copy buttons ─────────────────────────────────────────────────────────────

function copies(button: HTMLButtonElement, code: HTMLElement): void {
  button.addEventListener("click", async () => {
    try {
      await navigator.clipboard.writeText(code.textContent || "");
      button.textContent = "Copied";
    } catch {
      getSelection()!.selectAllChildren(code);
      button.textContent = "Selected";
    }
    setTimeout(() => { button.textContent = "Copy"; }, 1600);
  });
}

for (const button of document.querySelectorAll<HTMLButtonElement>(".cmd button")) {
  button.hidden = false;
  copies(button, button.parentElement!.querySelector<HTMLElement>("code")!);
}

// Every program gets a button too: the tour says to save one and run it.
for (const code of document.querySelectorAll<HTMLElement>("code.cyr")) {
  const panel = code.closest(".code");
  if (!panel) { continue; }
  const button = document.createElement("button");
  button.type = "button";
  button.textContent = "Copy";
  panel.append(button);
  copies(button, code);
}

// ── the sample picker ────────────────────────────────────────────────────────

const samples = Array.from(document.querySelectorAll<HTMLElement>(".sample"));
const picker = document.querySelector<HTMLElement>(".pick");

if (picker) {
  const tabs = samples.map((sample, i) => {
    const tab = document.createElement("button");
    tab.id = "tab-" + sample.id;
    tab.type = "button";
    tab.textContent = sample.dataset.name || "";
    tab.setAttribute("role", "tab");
    tab.setAttribute("aria-controls", sample.id);
    sample.setAttribute("role", "tabpanel");
    sample.setAttribute("aria-labelledby", tab.id);
    tab.addEventListener("click", () => { show(i); });
    tab.addEventListener("keydown", (e: KeyboardEvent) => {
      const step = e.key === "ArrowRight" ? 1 : e.key === "ArrowLeft" ? -1 : 0;
      if (step === 0) { return; }
      const next = (i + step + samples.length) % samples.length;
      show(next);
      tabs[next].focus();
    });
    return tab;
  });
  const show = (n: number): void => {
    samples.forEach((sample, i) => {
      sample.hidden = i !== n;
      tabs[i].setAttribute("aria-selected", String(i === n));
      tabs[i].tabIndex = i === n ? 0 : -1;
    });
  };
  picker.setAttribute("role", "tablist");
  picker.append(...tabs);
  show(0);
}

// ── the chain's small squares, at the scale of the large one ─────────────────

const scale = document.querySelector<HTMLElement>(".scale");
const steps = document.querySelector<HTMLElement>(".steps");
if (scale && steps) {
  const fit = new ResizeObserver(() => {
    const side = scale.clientWidth;
    steps.style.setProperty("--seed", side * Math.sqrt(29024 / 2705496) + "px");
    steps.style.setProperty("--cybs", side * Math.sqrt(23551 / 2705496) + "px");
  });
  fit.observe(scale);
}

// ── the tour's index ─────────────────────────────────────────────────────────

const index = document.querySelector<HTMLElement>(".tour aside");
if (index) {
  const near = new IntersectionObserver((seen) => {
    for (const s of seen) {
      if (!s.isIntersecting) { continue; }
      for (const a of index.querySelectorAll("a")) {
        if (a.hash === "#" + s.target.id) { a.setAttribute("aria-current", "true"); }
        else { a.removeAttribute("aria-current"); }
      }
    }
  }, { rootMargin: "-10% 0px -75% 0px" });
  for (const stop of document.querySelectorAll(".stop")) { near.observe(stop); }
}

// ── the wall: the seed, one brick a byte, laid from the bottom left ──────────

const wall = document.querySelector<HTMLCanvasElement>("#wall");
if (wall && typeof SEED === "string") { build(wall, Uint8Array.from(atob(SEED), (c) => c.charCodeAt(0))); }

function build(canvas: HTMLCanvasElement, seed: Uint8Array): void {
  const STEPS = [1, 0.76, 0.5, 0.24];            // the four courses of a stepped merlon
  const readout = document.querySelector<HTMLElement>("#byte")!;
  const pin = document.querySelector<HTMLElement>("#pin")!;
  const still = matchMedia("(prefers-reduced-motion: reduce)").matches;
  const night = matchMedia("(prefers-color-scheme: dark)");
  const pen = canvas.getContext("2d")!;
  let cols = 0, rows = 0, body = 0, period = 0;
  let cw = 0, ch = 0, width = 0;
  let at = new Int32Array(0);                    // the byte at each place, -1 for none
  let laid = false;

  const inMerlon = (col: number, up: number, crown: number, p: number): boolean => {
    const half = p / 2;
    return Math.abs((col + 0.5) % p - half) < half * STEPS[Math.min(3, Math.floor(up * 4 / crown))];
  };

  // Every byte gets one brick and no brick is spare, so the wall's shape follows from its width:
  // try near sizes and keep the one whose last course comes out fullest.
  function plan(w: number, h: number): void {
    const guess = Math.sqrt(w * h * 0.92 / (seed.length * 1.6));
    const want = Math.round(w / (guess * 1.6));
    const teeth = Math.max(5, Math.round(w / 118));
    let best = Infinity;
    for (let c = want - 5; c <= want + 5; c++) {
      const p = c / teeth;
      for (let crown = 16; crown <= 28; crown += 4) {
        let top = 0;
        for (let up = 0; up < crown; up++) {
          for (let col = 0; col < c; col++) { if (inMerlon(col, up, crown, p)) { top++; } }
        }
        const full = Math.ceil((seed.length - top) / c);
        const spare = c * full + top - seed.length;
        if (spare < best) { best = spare; cols = c; body = full; rows = full + crown; period = p; }
      }
    }
    cw = w / (cols - 0.5);                       // odd courses start half a brick in
    ch = h / rows;
  }

  function lettering(w: number, h: number): (x: number, y: number) => number {
    const c = document.createElement("canvas");
    c.width = Math.ceil(w);
    c.height = Math.ceil(h);
    const g = c.getContext("2d", { willReadFrequently: true })!;
    const lines = w < 700 ? ["CYR", "IUS"] : ["CYRIUS"];
    g.font = '100px "Special Gothic Expanded One", "Arial Black", sans-serif';
    const widest = Math.max(...lines.map((s) => g.measureText(s).width));
    const cap = 0.72;
    const bottom = ch * 32;                      // above the rosettes
    const top = h - body * ch + ch * 9;          // under the merlons
    const room = h - bottom - top;
    const size = Math.min(100 * w * 0.86 / widest, room / (lines.length * cap + (lines.length - 1) * 0.16) * 0.94);
    const block = size * (lines.length * cap + (lines.length - 1) * 0.16);
    g.font = size + 'px "Special Gothic Expanded One", "Arial Black", sans-serif';
    g.textAlign = "center";
    g.lineJoin = "round";
    lines.forEach((s, i) => {
      const y = top + (room - block) / 2 + size * (cap + i * (cap + 0.16));
      g.strokeStyle = "#800";
      g.lineWidth = cw * 3.4;
      g.strokeText(s, w / 2, y);
      g.fillStyle = "#f00";
      g.fillText(s, w / 2, y);
    });
    const px = g.getImageData(0, 0, c.width, c.height).data;
    return (x, y) => {
      const i = (Math.min(c.height - 1, Math.max(0, Math.round(y))) * c.width + Math.min(c.width - 1, Math.max(0, Math.round(x)))) * 4;
      return px[i + 3] < 128 ? 0 : px[i] > 190 ? 2 : 1;
    };
  }

  const TURQUOISE: Glaze[] = [[12, 122, 128], [16, 140, 142], [24, 156, 152], [10, 108, 120], [36, 170, 160], [14, 132, 138], [8, 98, 114], [28, 148, 150]];
  const LAPIS: Glaze[] = [[23, 58, 140], [28, 68, 158], [19, 49, 122], [33, 78, 172], [23, 58, 140], [17, 43, 108], [30, 72, 164], [21, 54, 132]];
  const WHITE: Glaze[] = [[255, 251, 240], [250, 243, 226], [255, 255, 250], [243, 234, 212], [255, 249, 235], [247, 239, 220], [255, 253, 246], [239, 229, 204]];
  const OCHRE: Glaze[] = [[245, 181, 46], [236, 168, 32], [250, 194, 74], [226, 156, 26], [245, 181, 46], [240, 174, 40], [252, 202, 92], [231, 162, 30]];

  function glaze(col: number, up: number, x: number, y: number, letter: number): Glaze[] {
    if (letter === 2) { return WHITE; }
    if (letter === 1) { return LAPIS; }
    if (up < 2 || (up >= 26 && up < 28)) { return OCHRE; }
    if (up < 26) {                               // a band of rosettes
      const across = width / Math.max(3, Math.round(width / (ch * 27)));
      const dx = x % across - across / 2;
      const dy = y - (canvas.clientHeight - ch * 14);
      const far = Math.hypot(dx, dy) / (ch * 10.6);
      if (far < 0.27) { return OCHRE; }
      const petal = Math.abs(((Math.atan2(dy, dx) / Math.PI + 1) * 4) % 1 - 0.5);
      return far > 0.36 && far < 1 && petal < 0.37 ? WHITE : LAPIS;
    }
    if (up >= body - 5 && up < body - 3) { return OCHRE; }
    if (up >= body - 3 && up < body) { return LAPIS; }
    if (up >= body) {                            // merlons, edged in lapis
      const crown = rows - body;
      const edge = !inMerlon(col - 1.6, up - body, crown, period) || !inMerlon(col + 1.6, up - body, crown, period)
        || up + 3 >= rows || !inMerlon(col, up - body + 2, crown, period);
      return !edge ? TURQUOISE : night.matches ? OCHRE : LAPIS;
    }
    return TURQUOISE;
  }

  function draw(): void {
    width = canvas.clientWidth;
    const height = canvas.clientHeight;
    const dpr = Math.min(3, devicePixelRatio || 1);
    plan(width, height);
    canvas.width = Math.round(width * dpr);
    canvas.height = Math.round(height * dpr);
    at = new Int32Array(cols * rows).fill(-1);

    const sheet = document.createElement("canvas");
    sheet.width = canvas.width;
    sheet.height = canvas.height;
    const g = sheet.getContext("2d")!;
    const letter = lettering(width, height);
    const joint = ch * dpr >= 3 ? 1 : 0;         // mortar, where a brick is tall enough for it
    let n = 0;
    for (let up = 0; up < rows && n < seed.length; up++) {
      const y = height - (up + 1) * ch;
      const top = Math.round(y * dpr);
      const tall = Math.round((y + ch) * dpr) - top - joint;
      for (let col = 0; col < cols && n < seed.length; col++) {
        if (up >= body && !inMerlon(col, up - body, rows - body, period)) { continue; }
        const x = (col - (up % 2 === 0 ? 0.5 : 0)) * cw;
        const left = Math.round(x * dpr);
        const byte = seed[n];
        const mx = x + cw / 2, my = y + ch / 2;
        const tone = glaze(col, up, mx, my, up < body ? letter(mx, my) : 0)[byte === 0 ? 0 : 1 + byte % 7];
        const right = Math.round((x + cw) * dpr);
        if (joint > 0) {                         // the mortar is the brick's own colour, darker
          g.fillStyle = "rgb(" + tone.map((v) => Math.round(v * 0.72)).join(",") + ")";
          g.fillRect(left, top, right - left, tall + joint);
        }
        g.fillStyle = "rgb(" + tone.join(",") + ")";
        g.fillRect(left, top, right - left - joint, tall);
        at[up * cols + col] = n;
        n++;
      }
    }

    const put = (part: number): void => {
      const h = Math.round(sheet.height * part);
      pen.clearRect(0, 0, canvas.width, canvas.height);
      if (h > 0) { pen.drawImage(sheet, 0, sheet.height - h, sheet.width, h, 0, sheet.height - h, sheet.width, h); }
    };
    if (laid || still || document.hidden) { put(1); laid = true; return; }
    laid = true;
    const began = performance.now();
    const lay = (now: number): void => {
      const t = Math.min(1, Math.max(0, (now - began) / 1100));
      put(1 - (1 - t) ** 2);
      if (t < 1) { requestAnimationFrame(lay); }
    };
    requestAnimationFrame(lay);
  }

  function part(n: number): string {
    if (n < 0x40) { return "ELF header"; }
    if (n < 0x78) { return "program header"; }
    return n < 0x7102 ? "code" : "data";
  }

  function point(e: PointerEvent): void {
    const box = canvas.getBoundingClientRect();
    const up = Math.floor((box.bottom - e.clientY) / ch);
    const col = Math.floor((e.clientX - box.left) / cw + (up % 2 === 0 ? 0.5 : 0));
    const n = up >= 0 && up < rows && col >= 0 && col < cols ? at[up * cols + col] : -1;
    if (n < 0) { pin.style.visibility = "hidden"; return; }
    const hex = (v: number, wide: number): string => v.toString(16).padStart(wide, "0");
    readout.textContent = "offset 0x" + hex(n, 4) + "  byte 0x" + hex(seed[n], 2) + "  " + part(n);
    pin.style.width = Math.max(6, cw) + "px";
    pin.style.height = Math.max(4, ch) + "px";
    pin.style.transform = "translate(" + (col - (up % 2 === 0 ? 0.5 : 0)) * cw + "px," + (canvas.offsetTop + canvas.clientHeight - (up + 1) * ch) + "px)";
    pin.style.visibility = "visible";
  }
  canvas.addEventListener("pointermove", point);
  canvas.addEventListener("pointerdown", point);
  canvas.addEventListener("pointerleave", () => { pin.style.visibility = "hidden"; });

  const start = (): void => {
    draw();
    const size = new ResizeObserver(() => {
      if (canvas.clientWidth !== width) { pin.style.visibility = "hidden"; draw(); }
    });
    size.observe(canvas);
    night.addEventListener("change", draw);
  };
  document.fonts.load('100px "Special Gothic Expanded One"').then(start, start);
}
