// Client-side rendering of ```mermaid code blocks into diagrams.
//
// Mermaid is large (~2.8MB), so it is lazy-loaded from jsDelivr only when a page
// actually contains a diagram. Diagrams re-render when the site theme toggles so
// they always match light/dark. Authors just write a fenced ```mermaid block.

let mermaidLoad = null;

function loadMermaid() {
  if (window.mermaid) return Promise.resolve(window.mermaid);
  if (!mermaidLoad) {
    mermaidLoad = new Promise((resolve, reject) => {
      const s = document.createElement("script");
      s.src = "https://cdn.jsdelivr.net/npm/mermaid@11/dist/mermaid.min.js";
      s.onload = () => resolve(window.mermaid);
      s.onerror = () => reject(new Error("mermaid failed to load"));
      document.head.appendChild(s);
    });
  }
  return mermaidLoad;
}

// Mermaid only understands hex/rgb/hsl colours, and the site's tokens are
// OKLCH, so each token is painted onto a 1x1 canvas and read back as sRGB.
let probe = null;

// Paints a CSS colour and returns it as hex, or null when the canvas cannot
// parse it: an invalid fillStyle is ignored, so the marker value stays put
// and the pixel would come out black.
function paint(value) {
  probe.fillStyle = "transparent";
  const unset = probe.fillStyle;
  probe.fillStyle = value;
  if (!value || probe.fillStyle === unset) return null;
  probe.clearRect(0, 0, 1, 1);
  probe.fillRect(0, 0, 1, 1);
  const [r, g, b] = probe.getImageData(0, 0, 1, 1).data;
  return "#" + [r, g, b].map((c) => c.toString(16).padStart(2, "0")).join("");
}

function tokenColour(name) {
  if (!probe) {
    const canvas = document.createElement("canvas");
    canvas.width = canvas.height = 1;
    probe = canvas.getContext("2d", { willReadFrequently: true });
  }
  const el = document.createElement("span");
  el.style.color = `var(${name})`;
  el.style.display = "none";
  document.body.appendChild(el);
  const value = getComputedStyle(el).color;
  el.remove();
  // A browser whose canvas cannot read OKLCH gets the page's own text colour
  // (body uses the ink token) instead of black; Mermaid can parse that form.
  const fallback = getComputedStyle(document.body).color;
  return paint(value) || paint(fallback) || fallback;
}

function tokenFont(name) {
  return getComputedStyle(document.documentElement).getPropertyValue(name).trim();
}

function mermaidTheme() {
  const paper = tokenColour("--color-paper-2");
  const surface = tokenColour("--color-paper-3");
  const ink = tokenColour("--color-ink");
  const ink2 = tokenColour("--color-ink-2");
  const control = tokenColour("--color-control");
  const rule = tokenColour("--color-rule");
  const accent = tokenColour("--color-accent");
  return {
    darkMode: document.documentElement.classList.contains("dark"),
    background: paper,
    fontFamily: tokenFont("--font-body"),
    fontSize: "14px",
    primaryColor: surface,
    primaryTextColor: ink,
    primaryBorderColor: control,
    secondaryColor: paper,
    secondaryTextColor: ink,
    secondaryBorderColor: control,
    tertiaryColor: paper,
    tertiaryTextColor: ink,
    tertiaryBorderColor: rule,
    lineColor: ink2,
    textColor: ink,
    mainBkg: surface,
    nodeBorder: control,
    nodeTextColor: ink,
    clusterBkg: paper,
    clusterBorder: rule,
    titleColor: ink,
    edgeLabelBackground: paper,
    noteBkgColor: surface,
    noteTextColor: ink,
    noteBorderColor: control,
    actorBkg: surface,
    actorBorder: control,
    actorTextColor: ink,
    actorLineColor: ink2,
    signalColor: ink2,
    signalTextColor: ink,
    labelBoxBkgColor: surface,
    labelBoxBorderColor: control,
    labelTextColor: ink,
    loopTextColor: ink,
    activationBkgColor: surface,
    activationBorderColor: accent,
    sequenceNumberColor: tokenColour("--color-accent-ink"),
    git0: accent,
    gitBranchLabel0: tokenColour("--color-accent-ink"),
    commitLabelColor: ink,
    commitLabelBackground: surface,
  };
}

function initMermaid(mermaid) {
  mermaid.initialize({
    startOnLoad: false,
    securityLevel: "strict",
    theme: "base",
    themeVariables: mermaidTheme(),
    fontFamily: tokenFont("--font-body"),
  });
}

async function toSvg(mermaid, src, seed) {
  const { svg } = await mermaid.render("trmmd-" + seed, src);
  return svg;
}

// Mermaid scales a diagram down to its box, which leaves the labels unreadable
// on a phone. Below the width of the article column the diagram stops
// shrinking and the .tr-mermaid box scrolls sideways instead.
const MIN_DIAGRAM_WIDTH = 640;

function keepDrawnSize(wrap) {
  const svg = wrap.querySelector("svg");
  const width = svg && svg.viewBox && svg.viewBox.baseVal && svg.viewBox.baseVal.width;
  if (width) svg.style.minWidth = Math.min(Math.ceil(width), MIN_DIAGRAM_WIDTH) + "px";
}

export async function renderMermaid() {
  const pres = [...document.querySelectorAll("pre")].filter(
    (p) => p.querySelector("code.language-mermaid") && !p.dataset.mmd,
  );
  if (!pres.length) return;

  // hide the raw source immediately so it doesn't flash before the diagram
  pres.forEach((p) => {
    p.dataset.mmd = "pending";
    p.classList.add("tr-mermaid-pending");
  });

  let mermaid;
  try {
    mermaid = await loadMermaid();
  } catch (_e) {
    pres.forEach((p) => p.classList.remove("tr-mermaid-pending"));
    return;
  }
  initMermaid(mermaid);

  let i = 0;
  for (const pre of pres) {
    const src = pre.querySelector("code").textContent;
    try {
      const svg = await toSvg(mermaid, src, Date.now().toString(36) + "-" + i++);
      const wrap = document.createElement("div");
      wrap.className = "tr-mermaid";
      wrap.dataset.mmdSrc = src;
      wrap.innerHTML = svg;
      keepDrawnSize(wrap);
      pre.replaceWith(wrap);
    } catch (_e) {
      // parse error: leave the source visible instead of an empty box
      pre.dataset.mmd = "err";
      pre.classList.remove("tr-mermaid-pending");
    }
  }
  setupThemeSync();
}

// --- asciinema terminal recordings ----------------------------------------
// Authors embed `<div data-asciinema="/casts/foo.cast"></div>`. Optional data
// attributes mirror the player options (data-rows, data-cols, data-autoplay,
// data-loop, data-speed, data-poster, data-idle-time-limit, data-start-at).
let aspLoad = null;

function loadAsciinema() {
  if (window.AsciinemaPlayer) return Promise.resolve(window.AsciinemaPlayer);
  if (!aspLoad) {
    aspLoad = new Promise((resolve, reject) => {
      if (!document.getElementById("tr-asciinema-css")) {
        const link = document.createElement("link");
        link.id = "tr-asciinema-css";
        link.rel = "stylesheet";
        link.href = "https://cdn.jsdelivr.net/npm/asciinema-player@3.8.0/dist/bundle/asciinema-player.min.css";
        document.head.appendChild(link);
      }
      const s = document.createElement("script");
      s.src = "https://cdn.jsdelivr.net/npm/asciinema-player@3.8.0/dist/bundle/asciinema-player.min.js";
      s.onload = () => resolve(window.AsciinemaPlayer);
      s.onerror = () => reject(new Error("asciinema-player failed to load"));
      document.head.appendChild(s);
    });
  }
  return aspLoad;
}

export async function mountAsciinema() {
  const els = [...document.querySelectorAll("[data-asciinema]")].filter((e) => !e.dataset.aspDone);
  if (!els.length) return;

  let ASP;
  try {
    ASP = await loadAsciinema();
  } catch (_e) {
    return;
  }

  for (const el of els) {
    el.dataset.aspDone = "1";
    const d = el.dataset;
    // "lumen" is the .asciinema-player-theme-lumen block in app.css, built on the tokens.
    const opts = {
      theme: "lumen",
      fit: "width",
      controls: true,
      terminalFontFamily: tokenFont("--font-mono"),
    };
    if (d.rows) opts.rows = parseInt(d.rows, 10);
    if (d.cols) opts.cols = parseInt(d.cols, 10);
    if (d.autoplay !== undefined) opts.autoPlay = true;
    if (d.loop !== undefined) opts.loop = true;
    if (d.speed) opts.speed = parseFloat(d.speed);
    if (d.poster) opts.poster = d.poster;
    if (d.idleTimeLimit) opts.idleTimeLimit = parseFloat(d.idleTimeLimit);
    if (d.startAt) opts.startAt = d.startAt;
    try {
      ASP.create(el.getAttribute("data-asciinema"), el, opts);
    } catch (_e) {
      /* leave the empty container if creation fails */
    }
  }
}

let themeSyncSet = false;
function setupThemeSync() {
  if (themeSyncSet) return;
  themeSyncSet = true;
  let last = document.documentElement.classList.contains("dark");

  new MutationObserver(async () => {
    const dark = document.documentElement.classList.contains("dark");
    if (dark === last) return;
    last = dark;
    const wraps = [...document.querySelectorAll(".tr-mermaid[data-mmd-src]")];
    if (!wraps.length || !window.mermaid) return;
    initMermaid(window.mermaid);
    let i = 0;
    for (const wrap of wraps) {
      try {
        wrap.innerHTML = await toSvg(window.mermaid, wrap.dataset.mmdSrc, "re-" + i++);
        keepDrawnSize(wrap);
      } catch (_e) {
        /* keep the previous render on error */
      }
    }
  }).observe(document.documentElement, { attributes: true, attributeFilter: ["class"] });
}
