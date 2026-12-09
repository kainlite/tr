// Real Linux shell challenge runner (v86).
//
// Boots a small real Linux (buildroot busybox) entirely in the browser via the
// v86 x86->WASM emulator, renders the serial console with xterm.js, and verifies
// a task by running a check command and matching its output. Heavy: this module
// is built as a SEPARATE bundle (priv/static/assets/v86-runner.js) and loaded on
// demand, so normal pages never download it.
//
// Assets (libv86.js, v86.wasm, BIOSes, kernel image, xterm.css) are served from
// /v86/. The kernel image is ~10MB, so the VM only boots when the user clicks
// "Start", not on page load.

import { Terminal } from "../../vendor/xterm/xterm.mjs";
import { recordSolve } from "./activity.js";
import { tokenHex, tokenValue } from "./tokens.js";
import { fill, uiStrings } from "../ui-strings.js";

// The runner's own words; the page's translated ones replace them (see ui-strings.js).
const ENGLISH = {
  use: "Click to use the terminal",
  release: "Press Esc twice to leave the terminal",
  tip: "real Linux, runs in your browser",
  title: "Real Linux shell",
  start_buildroot: "Start the Linux box (~10 MB, runs in your browser)",
  start_alpine: "Start the Linux box (Alpine + ssh & tools, runs in your browser)",
  solved_badge: "solved ✓",
  vm_badge: "real VM",
  booting_badge: "booting…",
  ready_badge: "ready",
  verify: "Verify",
  hint: "Hint",
  reboot: "Reboot",
  downloading: "Downloading the kernel and booting Linux…",
  booting: "Booting Linux…",
  caching: "Booting Linux… (cached {done} / {total} files)",
  starting_lab: "Starting the lab (ssh + tools)…",
  already_solved:
    "This challenge is already solved, the box is a fresh throwaway, feel free to poke around.",
  booted: "Booted! This is a real Linux shell. Do the task above, then click Verify.",
  checking: "Running the check inside the VM…",
  correct: "Correct, solved!",
  not_solved: "Not solved yet, check the task and try again.",
  rebooting: "Rebooting…",
  reboot_unsupported: "Reboot not supported, reload the page to restart.",
  load_failed: "Could not load the in-browser Linux runtime.",
};

// One Escape belongs to the guest: vim needs it to leave insert mode, and `Esc :wq` must reach it
// whole. A second Escape within this window releases the terminal instead of reaching the guest.
const DOUBLE_ESCAPE_MS = 600;

// Where the heavy v86 assets (kernel, wasm, BIOSes, alpine 9p rootfs) live.
// They are NOT in the Docker image; in prod they are served from jsDelivr (the
// kainlite/tr-lab-assets repo). Locally we use the files under /v86. Override
// anytime by setting window.TR_V86_BASE before the runner loads.
const V86_BASE =
  (typeof window !== "undefined" && window.TR_V86_BASE) ||
  (typeof location !== "undefined" &&
  (location.hostname === "localhost" || location.hostname === "127.0.0.1")
    ? "/v86"
    : "https://cdn.jsdelivr.net/gh/kainlite/tr-lab-assets@v1");
const STORAGE_PREFIX = "tr:challenge:";

// Bootable image profiles. A challenge selects one via `image` in its JSON
// (default "buildroot"). All profiles reuse the same v86 kernel (which already
// has 9p support); "alpine" mounts a full Alpine rootfs over 9p and chroots into
// it so real tools (openssh, curl, socat, dig, git, ...) are available.
const IMAGES = {
  buildroot: {
    label: "start_buildroot",
    memory: 128,
    options: {},
    cmdline: "tsc=reliable mitigations=off random.trust_cpu=on",
    // busybox boots straight to a shell prompt
    readyRe: /[#$%]\s$/,
  },
  alpine: {
    label: "start_alpine",
    memory: 256,
    options: {
      filesystem: {
        basefs: `${V86_BASE}/alpine/fs.json`,
        baseurl: `${V86_BASE}/alpine/base/`,
      },
    },
    cmdline: "tsc=reliable mitigations=off random.trust_cpu=on",
    // when the buildroot prompt appears, drop into the Alpine chroot lab
    bootPromptRe: /~%\s$/,
    setup:
      "mkdir -p /mnt/proc /mnt/sys /mnt/dev; mount -t proc proc /mnt/proc; " +
      "mount -t sysfs sysfs /mnt/sys; mount -t devtmpfs dev /mnt/dev; " +
      "mkdir -p /mnt/dev/pts; mount -t devpts devpts /mnt/dev/pts; " +
      "chroot /mnt /lab-init.sh\n",
    // lab-init prints this once sshd and the shell are ready
    readySentinel: "__LAB_READY__",
  },
};

let libPromise = null;
function loadLibV86() {
  if (window.V86) return Promise.resolve();
  if (!libPromise) {
    libPromise = new Promise((resolve, reject) => {
      const s = document.createElement("script");
      s.src = `${V86_BASE}/libv86.js`;
      s.onload = () => resolve();
      s.onerror = () => reject(new Error("failed to load libv86.js"));
      document.head.appendChild(s);
    });
  }
  return libPromise;
}

function ensureXtermCss() {
  if (document.getElementById("tr-xterm-css")) return;
  const link = document.createElement("link");
  link.id = "tr-xterm-css";
  link.rel = "stylesheet";
  link.href = `${V86_BASE}/xterm.css`;
  document.head.appendChild(link);
}

// The console's colours come from the --term-* tokens (the same in Day and
// Night). A colour the canvas cannot read is left out, so xterm keeps its own
// default for it instead of failing to parse it.
function terminalTheme() {
  const colours = {
    background: "--term-bg",
    foreground: "--term-fg",
    cursor: "--term-accent",
    cursorAccent: "--term-bg",
    black: "--term-bg-2",
    red: "--term-err",
    green: "--term-ok",
    yellow: "--term-warn",
    blue: "--term-blue",
    magenta: "--term-magenta",
    cyan: "--term-cyan",
    white: "--term-fg",
    brightBlack: "--term-muted",
    brightRed: "--term-err",
    brightGreen: "--term-ok",
    brightYellow: "--term-warn",
    brightBlue: "--term-blue",
    brightMagenta: "--term-magenta",
    brightCyan: "--term-cyan",
    brightWhite: "--term-fg",
  };
  const theme = {};
  for (const [key, token] of Object.entries(colours)) {
    const hex = tokenHex(token);
    if (hex) theme[key] = hex;
  }
  const selection = tokenHex("--term-control");
  // xterm paints the selection over the text, so it takes the control colour at 60% alpha.
  if (selection) theme.selectionBackground = selection + "99";
  return theme;
}

function escapeHtml(s) {
  return String(s)
    .replace(/&/g, "&amp;")
    .replace(/</g, "&lt;")
    .replace(/>/g, "&gt;")
    .replace(/"/g, "&quot;");
}

// v86 9p filesystem JSON: a tree of [name, size, mtime, mode, uid, gid, ref]
// where ref is a child array (dir), a "<8hex>.bin" content file, or a symlink
// target. Collect the unique content files so we can pre-warm them in parallel.
const BASE_FILE_RE = /^[0-9a-f]{8}\.bin$/;
function collectBaseFiles(fs) {
  const out = new Set();
  const walk = (nodes) => {
    for (const n of nodes) {
      const ref = n[6];
      if (Array.isArray(ref)) walk(ref);
      else if (typeof ref === "string" && BASE_FILE_RE.test(ref)) out.add(ref);
    }
  };
  walk((fs && fs.fsroot) || []);
  return Array.from(out);
}

class V86Runner {
  constructor(el, def) {
    this.el = el;
    this.def = def;
    this.storageKey = STORAGE_PREFIX + def.id;
    this.solved = this.loadSolved();
    this.emulator = null;
    this.term = null;
    this.capture = "";
    this.ready = false;
    this.setupSent = false;
    this.profile = IMAGES[def.image] || IMAGES.buildroot;
    this.words = uiStrings("terminal", ENGLISH);
    this.lastEscape = -Infinity;
  }

  loadSolved() {
    try {
      return !!(JSON.parse(localStorage.getItem(this.storageKey)) || {}).solved;
    } catch (_e) {
      return false;
    }
  }

  saveSolved() {
    try {
      localStorage.setItem(this.storageKey, JSON.stringify({ solved: true }));
    } catch (_e) {
      /* storage disabled */
    }
  }

  render() {
    const d = this.def;
    const w = this.words;
    this.el.classList.add("tr-challenge", "tr-v86");
    this.el.innerHTML = `
      <div class="tr-term-bar">
        <span class="tr-term-name">${escapeHtml(d.title || w.title)}</span>
        <span class="tr-term-steps" data-role="badge">${escapeHtml(this.solved ? w.solved_badge : w.vm_badge)}</span>
      </div>
      <div class="tr-term-progress"><span data-role="bar"></span></div>
      <div class="tr-term-task" data-role="instruction">${escapeHtml(d.instruction || "")}</div>
      <div class="tr-v86-screen" data-role="screen">
        <button type="button" class="tr-v86-start" data-role="start">▶ ${escapeHtml(w[this.profile.label])}</button>
      </div>
      <div class="tr-v86-status" data-role="status"></div>
      <div class="tr-term-foot">
        <div class="tr-term-foot-btns">
          <button type="button" class="lumen-btn lumen-btn--quiet" data-role="verify" disabled>${escapeHtml(w.verify)}</button>
          <button type="button" class="lumen-btn lumen-btn--quiet" data-role="hint">${escapeHtml(w.hint)}</button>
          <button type="button" class="lumen-btn lumen-btn--quiet" data-role="reboot" disabled>${escapeHtml(w.reboot)}</button>
        </div>
        <span class="tr-term-tip">${escapeHtml(w.tip)} &middot; ${escapeHtml(w.release)}</span>
      </div>`;

    this.badgeEl = this.el.querySelector('[data-role="badge"]');
    this.barEl = this.el.querySelector('[data-role="bar"]');
    this.statusEl = this.el.querySelector('[data-role="status"]');
    this.screenEl = this.el.querySelector('[data-role="screen"]');
    this.verifyBtn = this.el.querySelector('[data-role="verify"]');
    this.rebootBtn = this.el.querySelector('[data-role="reboot"]');

    if (this.solved) {
      this.badgeEl.classList.add("tr-term-steps-ok");
      this.el.classList.add("tr-solved");
      this.barEl.style.width = "100%";
    }

    this.el.querySelector('[data-role="start"]').addEventListener("click", () => this.start());
    this.verifyBtn.addEventListener("click", () => this.verify());
    this.rebootBtn.addEventListener("click", () => this.reboot());
    this.el.querySelector('[data-role="hint"]').addEventListener("click", () => {
      if (this.def.hint) this.setStatus(this.def.hint, "hint");
    });
  }

  setStatus(text, kind) {
    this.statusEl.textContent = text;
    this.statusEl.className = "tr-v86-status" + (kind ? " tr-v86-status-" + kind : "");
  }

  async start() {
    if (this.started) return;
    this.started = true;
    this.screenEl.innerHTML = "";
    this.setStatus(this.words.downloading, "muted");
    if (!this.solved) this.badgeEl.textContent = this.words.booting_badge;
    this.barEl.style.width = "20%";

    // xterm measures its cell size when it opens, so the mono face has to be
    // loaded first or the grid is laid out for the fallback font.
    const fontFamily = tokenValue("--font-mono");
    try {
      await document.fonts.load(`13px ${fontFamily}`);
    } catch (_e) {
      /* measure with whatever face is available */
    }

    this.term = new Terminal({
      cols: 80,
      rows: 24,
      fontSize: 13,
      fontFamily,
      cursorBlink: true,
      convertEol: false,
      theme: terminalTheme(),
    });
    this.term.open(this.screenEl);
    this.term.attachCustomKeyEventHandler((e) => this.onTerminalKey(e));

    // Click-to-interact overlay. The VM only captures keyboard + scroll once the
    // user clicks into it; clicking anywhere outside releases it again, so the
    // page's own scrolling and shortcuts keep working without a reload.
    this.overlay = document.createElement("div");
    this.overlay.className = "tr-v86-overlay";
    this.overlay.innerHTML =
      '<span class="tr-v86-spinner"></span>' +
      `<span class="tr-v86-ovtext" data-role="ovtext">${escapeHtml(this.words.booting)}</span>`;
    this.screenEl.appendChild(this.overlay);
    this.ovTextEl = this.overlay.querySelector('[data-role="ovtext"]');
    this.overlay.addEventListener("mousedown", (e) => {
      if (this.ready) {
        e.preventDefault();
        this.activate();
      }
    });
    this.overlay.addEventListener("keydown", (e) => {
      if (this.ready && (e.key === "Enter" || e.key === " ")) {
        e.preventDefault();
        this.activate();
      }
    });
    this._onDocDown = (e) => {
      if (this.active && !this.el.contains(e.target)) this.deactivate();
    };
    document.addEventListener("mousedown", this._onDocDown, true);

    // While inactive, the wheel must scroll the PAGE, not the terminal buffer.
    // xterm captures wheel on its viewport, so we intercept in the capture phase
    // and drive the page scroll ourselves; once active, xterm scrolls as usual.
    this.screenEl.addEventListener(
      "wheel",
      (e) => {
        if (this.active) return;
        e.preventDefault();
        e.stopPropagation();
        let dy = e.deltaY;
        if (e.deltaMode === 1) dy *= 16;
        else if (e.deltaMode === 2) dy *= window.innerHeight;
        window.scrollBy(0, dy);
      },
      { passive: false, capture: true },
    );

    const p = this.profile;
    // Warm the 9p filesystem cache in parallel with boot, so v86's on-demand,
    // one-file-at-a-time reads hit the browser cache instead of the network.
    if (p.options && p.options.filesystem && p.options.filesystem.basefs) {
      this.prefetchFilesystem(p.options.filesystem.basefs, p.options.filesystem.baseurl);
    }

    this.emulator = new window.V86({
      wasm_path: `${V86_BASE}/v86.wasm`,
      memory_size: p.memory * 1024 * 1024,
      vga_memory_size: 2 * 1024 * 1024,
      bios: { url: `${V86_BASE}/seabios.bin` },
      vga_bios: { url: `${V86_BASE}/vgabios.bin` },
      bzimage: { url: `${V86_BASE}/buildroot-bzimage68.bin`, async: false },
      filesystem: {},
      cmdline: p.cmdline,
      autostart: true,
      disable_keyboard: true,
      ...p.options,
    });

    this.emulator.add_listener("serial0-output-byte", (byte) => {
      const ch = String.fromCharCode(byte);
      this.term.write(ch);
      this.capture += ch;
      if (this.capture.length > 200000) this.capture = this.capture.slice(-100000);
      this.onSerial();
    });

    this.term.onData((data) => {
      if (this.emulator) this.emulator.serial0_send(data);
    });
  }

  onSerial() {
    if (this.ready) return;
    const p = this.profile;
    // Images that need post-boot setup (e.g. alpine): once the base shell prompt
    // shows, send the setup that chroots into the rich rootfs.
    if (p.setup && !this.setupSent && p.bootPromptRe.test(this.capture.slice(-4))) {
      this.setupSent = true;
      this.setStatus(this.words.starting_lab, "muted");
      this.emulator.serial0_send(p.setup);
      return;
    }
    if (p.readySentinel) {
      if (this.capture.includes(p.readySentinel)) this.onReady();
    } else if (p.readyRe && p.readyRe.test(this.capture.slice(-4))) {
      this.onReady();
    }
  }

  onReady() {
    this.ready = true;
    this.setStatus(this.solved ? this.words.already_solved : this.words.booted, this.solved ? "ok" : "");
    this.verifyBtn.disabled = false;
    this.rebootBtn.disabled = false;
    if (!this.solved) this.badgeEl.textContent = this.words.ready_badge;
    this.barEl.style.width = this.solved ? "100%" : "55%";
    // Switch the overlay to "click to interact": don't auto-grab the keyboard,
    // so the page stays scrollable until the user opts into the terminal.
    if (this.overlay) {
      this.overlay.classList.add("tr-v86-overlay-ready");
      this.setOverlayText("▶ " + this.words.use);
      // Ready, the overlay is the control that gives the terminal the keyboard.
      this.overlay.setAttribute("role", "button");
      this.overlay.setAttribute("tabindex", "0");
      this.overlay.setAttribute("aria-label", this.words.use);
    }
    // Optional per-challenge scenario seeding (create files to fix, data to
    // search, etc). Runs once in the shell after the box is ready.
    if (this.def.setup && !this.setupRan) {
      this.setupRan = true;
      setTimeout(() => {
        if (this.emulator) this.emulator.serial0_send(this.def.setup + "\n");
      }, 700);
    }
  }

  setOverlayText(text) {
    if (this.ovTextEl) this.ovTextEl.textContent = text;
  }

  // Escape while the terminal has the keyboard (see DOUBLE_ESCAPE_MS). Returning false keeps the
  // key from xterm, so it never reaches the guest.
  onTerminalKey(e) {
    if (e.key !== "Escape" || e.type !== "keydown" || !this.active || e.repeat) return true;
    const now = e.timeStamp || performance.now();
    if (now - this.lastEscape <= DOUBLE_ESCAPE_MS) {
      this.lastEscape = -Infinity;
      // Released once xterm is done with this event; focus then moves to the control that takes
      // the keyboard back, so Enter resumes typing.
      setTimeout(() => this.deactivate({ focusOverlay: true }), 0);
      return false;
    }
    this.lastEscape = now;
    return true;
  }

  activate() {
    if (!this.term) return;
    this.lastEscape = -Infinity;
    this.active = true;
    this.el.classList.add("tr-v86-active");
    if (this.overlay) this.overlay.style.display = "none";
    this.term.focus();
  }

  deactivate({ focusOverlay = false } = {}) {
    this.active = false;
    this.el.classList.remove("tr-v86-active");
    if (this.overlay) this.overlay.style.display = "";
    if (this.term) this.term.blur();
    if (focusOverlay && this.overlay && this.ready) this.overlay.focus();
  }

  // Fetch all 9p content files in parallel to warm the browser HTTP cache, so
  // the guest's sequential on-demand reads are served locally. Best-effort: any
  // failure just falls back to v86 fetching that file on demand.
  async prefetchFilesystem(fsUrl, baseUrl) {
    let names;
    try {
      names = collectBaseFiles(await fetch(fsUrl).then((r) => r.json()));
    } catch (_e) {
      return;
    }
    const total = names.length;
    let done = 0;
    let idx = 0;
    const worker = async () => {
      while (idx < total && !this.prefetchAbort) {
        const name = names[idx++];
        try {
          await fetch(baseUrl + name).then((r) => r.arrayBuffer());
        } catch (_e) {
          /* ignore: v86 will retry this file on demand */
        }
        done += 1;
        if (!this.ready) {
          this.setOverlayText(
            fill(this.words.caching, { done: done.toLocaleString(), total: total.toLocaleString() }),
          );
        }
      }
    };
    await Promise.all(Array.from({ length: 24 }, () => worker()));
  }

  // Pull out just the check command's real output. The serial stream also
  // contains the shell's echo of the command we sent, and that echo includes
  // the expected token literally (e.g. `echo PERM_OK`), which would otherwise
  // always match. We bracket the real output with unique markers and read only
  // between the markers' *output* occurrence (the last OPEN), not the echo.
  extractVerifyOutput(raw, open, close) {
    const o = raw.lastIndexOf(open);
    if (o === -1) return raw;
    const tail = raw.slice(o + open.length);
    const c = tail.indexOf(close);
    return c === -1 ? tail : tail.slice(0, c);
  }

  async verify() {
    const v = this.def.verify;
    if (!v || !this.emulator) return;
    this.setStatus(this.words.checking, "muted");
    const start = this.capture.length;
    const OPEN = "TRVo8x7q";
    const CLOSE = "TRVc8x7q";
    this.emulator.serial0_send(`printf '\\n${OPEN}\\n'; ${v.command}; printf '${CLOSE}\\n'\n`);
    await new Promise((r) => setTimeout(r, v.wait_ms || 1500));
    const out = this.extractVerifyOutput(this.capture.slice(start), OPEN, CLOSE);

    const patterns = (v.expect_all || [v.expect]).filter(Boolean).map((s) => new RegExp(s, "i"));
    const passed = patterns.length > 0 && patterns.every((re) => re.test(out));

    if (passed) {
      this.solved = true;
      this.saveSolved();
      recordSolve(this.def.id);
      this.badgeEl.textContent = this.words.solved_badge;
      this.badgeEl.classList.add("tr-term-steps-ok");
      this.el.classList.add("tr-solved");
      this.barEl.style.width = "100%";
      this.setStatus(v.success || this.words.correct, "ok");
    } else {
      this.setStatus(v.fail || this.words.not_solved, "err");
    }
  }

  reboot() {
    if (!this.emulator) return;
    this.ready = false;
    this.capture = "";
    this.setupSent = false;
    this.setupRan = false;
    this.verifyBtn.disabled = true;
    this.rebootBtn.disabled = true;
    if (this.term) this.term.reset();
    this.deactivate();
    if (this.overlay) {
      this.overlay.classList.remove("tr-v86-overlay-ready");
      this.overlay.removeAttribute("role");
      this.overlay.removeAttribute("tabindex");
      this.overlay.removeAttribute("aria-label");
      this.setOverlayText(this.words.booting);
    }
    this.setStatus(this.words.rebooting, "muted");
    try {
      this.emulator.restart();
    } catch (_e) {
      this.setStatus(this.words.reboot_unsupported, "err");
    }
  }
}

export async function mount(el, def) {
  ensureXtermCss();
  try {
    await loadLibV86();
  } catch (_e) {
    el.classList.add("tr-challenge");
    el.textContent = uiStrings("terminal", ENGLISH).load_failed;
    return;
  }
  new V86Runner(el, def).render();
}

window.TrV86 = { mount };
