// app.js
// If you want to use Phoenix channels, run `mix help phx.gen.channel`
// to get started and then uncomment the line below.
// import "./user_socket.js"

// You can include dependencies in two ways.
//
// The simplest option is to put them in assets/vendor and
// import them using relative paths:
//
//     import "../vendor/some-package.js"
//
// Alternatively, you can `npm install some-package --prefix assets` and import
// them using a path starting with the package name:
//
//     import "some-package"
//

// Include phoenix_html to handle method=PUT/DELETE in forms and buttons.
import "phoenix_html";
// Establish Phoenix Socket and LiveView configuration.
import { Socket } from "phoenix";
import { LiveSocket } from "phoenix_live_view";
import topbar from "../vendor/topbar";
import * as CookieConsent from "../vendor/cookieconsent.esm";
import hljs from "../vendor/highlight.min.js";
import { mountChallenge } from "./challenges/index.js";
import { mountMystery } from "./mystery.js";
import { renderMermaid, mountAsciinema } from "./markdown.js";
import { initPalette } from "./palette.js";
import { initLabRewards } from "./labs-rewards.js";
import { tokenColour, tokenHex } from "./challenges/tokens.js";
import { uiStrings } from "./ui-strings.js";

let Hooks = {};

// Mounts an interactive challenge widget inside a post. The placeholder lives in
// the post markdown as:
//   <div id="..." phx-hook="Challenge" phx-update="ignore"
//        data-challenge="<id>" data-mode="scripted"></div>
// phx-update="ignore" keeps LiveView from patching the widget's DOM.
Hooks.Challenge = {
  mounted() {
    mountChallenge(this.el);
  },
};

Hooks.Mystery = {
  mounted() {
    mountMystery(this.el);
  },
};

// Labs index: reads per-challenge completion from localStorage (the same keys
// the challenge runners write) and decorates the page with checkmarks, per-track
// progress, and an overall counter. Purely client-side, no server round-trip.
Hooks.LabProgress = {
  mounted() {
    this.run();
    this._onFocus = () => this.run();
    window.addEventListener("focus", this._onFocus);
  },
  destroyed() {
    window.removeEventListener("focus", this._onFocus);
  },
  solved(id) {
    try {
      return !!(JSON.parse(localStorage.getItem("tr:challenge:" + id)) || {}).solved;
    } catch (_e) {
      return false;
    }
  },
  run() {
    this.el.querySelectorAll("[data-lab-id]").forEach((a) => {
      const ok = this.solved(a.getAttribute("data-lab-id"));
      a.classList.toggle("lumen-lab--done", ok);
      const c = a.querySelector("[data-lab-check]");
      if (c) c.textContent = ok ? "✓" : "○";
    });
    this.el.querySelectorAll("[data-track]").forEach((t) => {
      const labs = t.querySelectorAll("[data-lab-id]");
      const done = [...labs].filter((a) => this.solved(a.getAttribute("data-lab-id"))).length;
      const complete = labs.length > 0 && done === labs.length;
      // The track's card and its entry in the index at the top show the same count.
      const slug = t.getAttribute("data-track");
      const index = this.el.querySelector(`[data-index-track="${slug}"]`);
      [t, index].forEach((el) => {
        if (!el) return;
        const cnt = el.querySelector("[data-track-count]");
        if (cnt) cnt.textContent = `${done} / ${labs.length}`;
        el.classList.toggle("lumen-track--complete", complete);
      });
      const bar = t.querySelector("[data-track-bar]");
      if (bar) bar.style.width = labs.length ? Math.round((done / labs.length) * 100) + "%" : "0%";
      const rewards = t.querySelector("[data-track-rewards]");
      if (rewards) rewards.hidden = !complete;
    });
    const ids = new Set();
    this.el.querySelectorAll("[data-lab-id]").forEach((a) => ids.add(a.getAttribute("data-lab-id")));
    let done = 0;
    ids.forEach((id) => {
      if (this.solved(id)) done++;
    });
    const total = ids.size;
    const doneEl = this.el.querySelector("[data-labs-done]");
    const totalEl = this.el.querySelector("[data-labs-total]");
    const barEl = this.el.querySelector("[data-labs-bar]");
    if (doneEl) doneEl.textContent = done;
    if (totalEl) totalEl.textContent = total;
    if (barEl) barEl.style.width = total ? Math.round((done / total) * 100) + "%" : "0%";

    this.renderActivity();
  },
  fmt(d) {
    const p = (n) => String(n).padStart(2, "0");
    return d.getFullYear() + "-" + p(d.getMonth() + 1) + "-" + p(d.getDate());
  },
  // current streak: consecutive active days ending today/yesterday, with one
  // "freeze" so a single missed day does not reset it.
  streak(dates) {
    const dayMs = 86400000;
    let cursor = new Date();
    cursor.setHours(0, 0, 0, 0);
    if (!dates.has(this.fmt(cursor))) cursor = new Date(cursor.getTime() - dayMs);
    let s = 0;
    let frozen = false;
    while (true) {
      if (dates.has(this.fmt(cursor))) {
        s++;
        cursor = new Date(cursor.getTime() - dayMs);
      } else if (!frozen && s > 0) {
        frozen = true;
        cursor = new Date(cursor.getTime() - dayMs);
      } else {
        break;
      }
    }
    return s;
  },
  longestStreak(dates) {
    const sorted = [...dates].sort();
    if (!sorted.length) return 0;
    const dayMs = 86400000;
    let best = 1;
    let run = 1;
    for (let i = 1; i < sorted.length; i++) {
      const gap = Math.round((new Date(sorted[i]) - new Date(sorted[i - 1])) / dayMs);
      run = gap === 1 ? run + 1 : 1;
      if (run > best) best = run;
    }
    return best;
  },
  renderActivity() {
    const wrap = this.el.querySelector("[data-streak]");
    if (!wrap) return;
    let log = {};
    try {
      log = JSON.parse(localStorage.getItem("tr:lab-activity") || "{}");
    } catch (_e) {
      /* none */
    }
    const dates = new Set(Object.keys(log));
    const total = Object.values(log).reduce((a, b) => a + b, 0);
    if (total === 0) {
      wrap.hidden = true;
      return;
    }
    wrap.hidden = false;
    const set = (sel, v) => {
      const e = wrap.querySelector(sel);
      if (e) e.textContent = v;
    };
    set("[data-streak-current]", this.streak(dates));
    set("[data-streak-longest]", this.longestStreak(dates));
    set("[data-streak-total]", total);

    const hm = wrap.querySelector("[data-heatmap]");
    if (!hm) return;
    const weeks = 18;
    const dayMs = 86400000;
    const today = new Date();
    today.setHours(0, 0, 0, 0);
    const start = new Date(today.getTime() - (weeks * 7 - 1) * dayMs);
    start.setDate(start.getDate() - start.getDay());
    const cells = [];
    for (let d = new Date(start); d <= today; d = new Date(d.getTime() + dayMs)) {
      const key = this.fmt(d);
      const n = log[key] || 0;
      const lvl = n === 0 ? 0 : n === 1 ? 1 : n <= 3 ? 2 : 3;
      cells.push(
        `<span class="lumen-heatmap__cell lumen-heatmap__cell--${lvl}" title="${key}: ${n}"></span>`,
      );
    }
    hm.innerHTML = `<div class="lumen-heatmap__grid">${cells.join("")}</div>`;
  },
};

Hooks.Scroll = {
  mounted() {
    this.el.addEventListener("click", () => {
      document.getElementById("comment_form").scrollIntoView();
    });
  },
};

// Reading-progress rail + TOC scroll-spy for blog posts. Fills the top rail as
// you scroll the article and marks the section being read in the "On this
// page" TOC: the last (enhanced) heading that has passed the top quarter of
// the viewport. Above the first heading nothing is marked.
Hooks.ReadingProgress = {
  mounted() {
    this.bar = document.querySelector(".lumen-progress [data-role='bar']");
    this.headings = Array.from(this.el.querySelectorAll("h2,h3,h4,h5,h6")).filter((h) =>
      h.querySelector(".tr-anchor"),
    );
    this.tocLinks = Array.from(document.querySelectorAll("[data-toc-id]"));
    // One heading id maps to a link in each TOC (the rail on wide screens and
    // the collapsed list on narrow ones); mark them all.
    this.byId = {};
    this.tocLinks.forEach((a) => {
      const id = a.getAttribute("data-toc-id");
      (this.byId[id] = this.byId[id] || []).push(a);
    });
    this.current = undefined;
    this._frame = null;
    this._onScroll = () => {
      if (this._frame) return;
      this._frame = requestAnimationFrame(() => {
        this._frame = null;
        this.update();
      });
    };
    window.addEventListener("scroll", this._onScroll, { passive: true });
    window.addEventListener("resize", this._onScroll, { passive: true });
    this.update();
  },
  destroyed() {
    window.removeEventListener("scroll", this._onScroll);
    window.removeEventListener("resize", this._onScroll);
    if (this._frame) cancelAnimationFrame(this._frame);
  },
  update() {
    if (this.bar) {
      const rect = this.el.getBoundingClientRect();
      const total = rect.height - window.innerHeight;
      const pct = total > 0 ? Math.min(100, Math.max(0, (-rect.top / total) * 100)) : 0;
      this.bar.style.width = pct + "%";
    }
    this.spy();
  },
  spy() {
    if (!this.headings.length || !this.tocLinks.length) return;
    const line = window.innerHeight * 0.25;
    let id = null;
    for (const h of this.headings) {
      if (h.getBoundingClientRect().top > line) break;
      id = h.id;
    }
    if (id === this.current) return;
    this.current = id;
    this.tocLinks.forEach((a) => {
      a.classList.remove("tr-toc-active");
      a.removeAttribute("aria-current");
    });
    (this.byId[id] || []).forEach((a) => {
      a.classList.add("tr-toc-active");
      a.setAttribute("aria-current", "location");
      this.keepInRail(a);
    });
    // Back above the first heading: the rail shows its start again instead of staying wherever the
    // last marked row had scrolled it.
    if (id === null) {
      document.querySelectorAll("[data-toc='rail']").forEach((rail) => {
        rail.scrollTop = 0;
      });
    }
  },
  // A long TOC scrolls inside the sticky rail; keep the marked row in view.
  // scrollIntoView would also move the page, so only the rail is scrolled.
  keepInRail(link) {
    const rail = link.closest("[data-toc='rail']");
    if (!rail || rail.scrollHeight <= rail.clientHeight) return;
    const top = link.getBoundingClientRect().top - rail.getBoundingClientRect().top + rail.scrollTop;
    const bottom = top + link.offsetHeight;
    if (top < rail.scrollTop) {
      rail.scrollTop = top;
    } else if (bottom > rail.scrollTop + rail.clientHeight) {
      rail.scrollTop = bottom - rail.clientHeight;
    }
  },
};

Hooks.CopyHtml = {
  mounted() {
    this.handleEvent("copy_to_clipboard", ({ text, target }) => {
      if (target !== this.el.id) return;
      const btn = this.el;
      const htmlBlob = new Blob([text], { type: "text/html" });
      const textBlob = new Blob([text], { type: "text/plain" });
      const item = new ClipboardItem({ "text/html": htmlBlob, "text/plain": textBlob });
      if (navigator.clipboard && navigator.clipboard.write && window.isSecureContext) {
        navigator.clipboard.write([item]).then(() => {
          this.flash(btn);
        }).catch(() => {
          this.fallbackCopy(text, btn);
        });
      } else {
        this.fallbackCopy(text, btn);
      }
    });
  },
  flash(btn) {
    const original = btn.innerText;
    btn.innerText = uiStrings("code", { html_copied: "Copied!" }).html_copied;
    setTimeout(() => { btn.innerText = original; }, 1500);
  },
  fallbackCopy(text, btn) {
    const textarea = document.createElement("textarea");
    textarea.value = text;
    textarea.style.position = "fixed";
    textarea.style.opacity = "0";
    document.body.appendChild(textarea);
    textarea.select();
    document.execCommand("copy");
    document.body.removeChild(textarea);
    this.flash(btn);
  },
};

Hooks.CopyToClipboard = {
  mounted() {
    this.run();
  },
  reconnected() {
    this.run();
  },
  run() {
    // The labels come from the page, translated (TrWeb.Layouts.ui_strings/1), with English as the fallback.
    let words = {};
    try {
      words = JSON.parse(document.getElementById("tr-ui-strings").textContent).code || {};
    } catch (_e) {
      /* no strings block: keep the English labels */
    }
    const copyButtonLabel = words.copy || "Copy Code";
    const copiedLabel = words.copied || "Code Copied";
    const failedLabel = words.failed || "Copy failed";

    // only add buttons if the browser supports the Clipboard API
    if (!navigator.clipboard) return;

    // Each code block gets a bar with its language and a copy button. The code
    // scrolls sideways under the bar, so the button never scrolls out of reach.
    document.querySelectorAll(".lumen-prose pre").forEach((block) => {
      const code = block.querySelector(":scope > code");
      // reconnects re-run this, and mermaid blocks are replaced by a diagram
      if (!code || block.querySelector(":scope > .lumen-code__bar")) return;
      if (code.classList.contains("language-mermaid")) return;

      const bar = document.createElement("div");
      bar.className = "lumen-code__bar";

      const lang = (code.className.match(/(?:^|\s)language-([\w+#.-]+)/) || [])[1];
      const label = document.createElement("span");
      label.className = "lumen-code__lang";
      label.textContent = lang || "";
      bar.appendChild(label);

      const button = document.createElement("button");
      button.type = "button";
      button.className = "lumen-code__copy";
      button.innerText = copyButtonLabel;
      button.addEventListener("click", async () => {
        await copyCode(block, button);
      });
      bar.appendChild(button);

      block.insertBefore(bar, code);
    });

    async function copyCode(block, button) {
      let code = block.querySelector("code");
      let text = code.innerText;

      try {
        await navigator.clipboard.writeText(text);

        // visual feedback that task is completed
        button.innerText = copiedLabel;

        setTimeout(() => {
          button.innerText = copyButtonLabel;
        }, 700);
      } catch (err) {
        console.error("Failed to copy text: ", err);
        button.innerText = failedLabel;

        setTimeout(() => {
          button.innerText = copyButtonLabel;
        }, 700);
      }
    }
  },
};

let csrfToken = document
  .querySelector("meta[name='csrf-token']")
  .getAttribute("content");
let liveSocket = new LiveSocket("/live", Socket, {
  params: { _csrf_token: csrfToken },
  hooks: Hooks,
});

// Show progress bar on live navigation and form submits. The bar is drawn on a canvas, so it takes
// the accent token as hex, read each time it starts so it follows the theme toggle; it casts no shadow.
function paintTopbar() {
  topbar.config({
    barColors: { 0: tokenHex("--color-accent") || tokenColour("--color-accent") },
    shadowBlur: 0,
    shadowColor: "transparent",
  });
}
window.addEventListener("phx:page-loading-start", (_info) => {
  paintTopbar();
  topbar.show(300);
});
window.addEventListener("phx:page-loading-stop", (_info) => {
  topbar.hide();
  hljs.highlightAll();
  renderMermaid();
  mountAsciinema();
});

// connect if there are any LiveViews on the page
liveSocket.connect();

// Cmd/Ctrl-K command palette
initPalette();

// Per-track certificate + badge rewards on the /labs page
initLabRewards();

liveSocket.disableDebug();
// expose liveSocket on window for web console debug logs and latency simulation:
// >> liveSocket.enableDebug()
// >> liveSocket.enableLatencySim(1000)  // enabled for duration of browser session
// >> liveSocket.disableLatencySim()
window.liveSocket = liveSocket;

window.addEventListener("phx:live_reload:attached", ({ detail: reloader }) => {
  // enable server log streaming to client.
  // disable with reloader.disableServerLogs()
  reloader.enableServerLogs();
});

// https://elixirforum.com/t/how-to-add-dark-mode-for-phoenix-1-7/54356/3
function darkExpected() {
  return (
    localStorage.theme === "dark" ||
    (!("theme" in localStorage) &&
      window.matchMedia("(prefers-color-scheme: dark)").matches)
  );
}

function initDarkMode() {
  // The first paint already has the class from theme.js (loaded in <head>); this keeps it in step
  // after load and on every toggle.
  if (darkExpected()) {
    document.documentElement.classList.add("dark");
    document.documentElement.classList.add("cc--darkmode");
  } else {
    document.documentElement.classList.remove("dark");
    document.documentElement.classList.remove("cc--darkmode");
  }
}

window.addEventListener("toogle-darkmode", () => {
  if (darkExpected()) {
    localStorage.theme = "light";
    document.documentElement.style.setProperty("color-scheme", "light");
  } else {
    localStorage.theme = "dark";
    document.documentElement.style.setProperty("color-scheme", "dark");
  }
  initDarkMode();
});

initDarkMode();

const pathname = window.location.pathname;
const defaultLanguage =
  pathname === "/es" || pathname.startsWith("/es/") ? "es" : "en";

CookieConsent.run({
  guiOptions: {
    consentModal: {
      layout: "box wide",
      position: "bottom right",
      equalWeightButtons: true,
      flipButtons: false,
    },
    preferencesModal: {
      layout: "box",
      position: "right",
      equalWeightButtons: true,
      flipButtons: false,
    },
  },
  categories: {
    necessary: {
      readOnly: true,
    },
  },
  language: {
    default: defaultLanguage,
    autoDetect: "browser",
    translations: {
      es: {
        consentModal: {
          title: "Cookies",
          description:
            "Por favor, aceptá el uso de cookies para poder seguir navegando en nuestro sitio.",
          acceptAllBtn: "Aceptar todo",
          showPreferencesBtn: "Preferencias",
          footer:
            '<a href="https://segfault.pw/privacy">Política de privacidad</a>',
        },
        preferencesModal: {
          title: "Consentimiento de cookies",
          acceptAllBtn: "Aceptar todo",
          savePreferencesBtn: "Guardar",
          closeIconLabel: "Cerrar",
          serviceCounterLabel: "Servicio|Servicios",
          sections: [
            {
              title: "Uso de cookies",
              description:
                "Utilizamos únicamente las cookies necesarias para garantizar el correcto funcionamiento del sitio web. Solo hay dos cookies: una para mantener la información de tu sesión (puramente funcional) y cc_cookie, que se utiliza para guardar tus preferencias de cookies. No servimos anuncios de terceros. Al utilizar este sitio, aceptás los términos de privacidad de este sitio.",
            },
            {
              title: "Más información",
              description:
                'Por cualquier consulta relacionada al sitio o las cookies, por favor escribinos a través del <a class="cc__link" href="/es/contact">formulario de contacto</a>.',
            },
          ],
        },
      },
      en: {
        consentModal: {
          title: "Cookies",
          description:
            "Please accept the usage of cookies to be able to continue browsing our site.",
          acceptAllBtn: "Accept all",
          showPreferencesBtn: "Manage preferences",
          footer: '<a href="https://segfault.pw/privacy">Privacy Policy</a>',
        },
        preferencesModal: {
          title: "Consent Preferences Center",
          acceptAllBtn: "Accept all",
          savePreferencesBtn: "Save preferences",
          closeIconLabel: "Close modal",
          serviceCounterLabel: "Service|Services",
          sections: [
            {
              title: "Cookie Usage",
              description:
                "We use only necessary cookies to ensure the website works properly. There are two cookies: one to maintain your session information (purely functional), and cc_cookie which is used to save your cookie preferences. We do not serve third-party ads. By using this site you are agreeing to the privacy terms from this site.",
            },
            {
              title: "More information",
              description:
                'For any query in relation to my policy on cookies and your choices, please reach out through the <a class="cc__link" href="/en/contact">contact form</a>.',
            },
          ],
        },
      },
    },
  },
});
