// "Debugging mystery" runner: a choose-your-own-adventure troubleshooting
// scenario. Each node shows a situation (terminal output / observation) and a
// set of choices; choices branch the story. Terminal nodes either solve the
// mystery (you found the root cause) or dead-end with the lesson for that wrong
// turn and a way back. Authored as JSON in priv/static/mysteries/<id>.json and
// embedded with <div phx-hook="Mystery" data-mystery="<id>">.

import { uiStrings } from "./ui-strings.js";

const STORAGE_PREFIX = "tr:mystery:";

// The runner's own words; the page's translated ones replace them (see ui-strings.js).
const ENGLISH = {
  title: "Debugging mystery",
  badge: "mystery",
  solved_badge: "solved ✓",
  restart: "Start over",
  tip: "work the problem, pick your next move",
  solved: "Solved!",
  deadend: "That wasn't it.",
  back: "← Back, try another angle",
  load_failed: "Could not load this debugging mystery.",
};

function escapeHtml(s) {
  return String(s)
    .replace(/&/g, "&amp;")
    .replace(/</g, "&lt;")
    .replace(/>/g, "&gt;")
    .replace(/"/g, "&quot;");
}

class MysteryRunner {
  constructor(el, def) {
    this.el = el;
    this.def = def;
    this.nodes = def.nodes || {};
    this.storageKey = STORAGE_PREFIX + def.id;
    this.solved = this.loadSolved();
    this.words = uiStrings("mystery", ENGLISH);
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
    const w = this.words;
    this.el.classList.add("tr-challenge", "tr-scripted");
    this.el.innerHTML = `
      <div class="tr-term-bar">
        <span class="tr-term-name">${escapeHtml(this.def.title || w.title)}</span>
        <span class="tr-term-steps" data-role="badge">${escapeHtml(this.solved ? w.solved_badge : w.badge)}</span>
      </div>
      <div class="tr-term-task" data-role="intro">${escapeHtml(this.def.intro || "")}</div>
      <div class="tr-mystery-body" data-role="body"></div>
      <div class="tr-term-foot">
        <div class="tr-term-foot-btns">
          <button type="button" class="lumen-btn lumen-btn--quiet" data-role="restart">${escapeHtml(w.restart)}</button>
        </div>
        <span class="tr-term-tip">${escapeHtml(w.tip)}</span>
      </div>`;

    this.bodyEl = this.el.querySelector('[data-role="body"]');
    this.badgeEl = this.el.querySelector('[data-role="badge"]');
    if (this.solved) this.badgeEl.classList.add("tr-term-steps-ok");
    this.el.querySelector('[data-role="restart"]').addEventListener("click", () => this.goto(this.def.start));
    this.goto(this.def.start);
  }

  goto(id) {
    const node = this.nodes[id];
    if (!node) return;

    this.bodyEl.innerHTML =
      '<div class="tr-mystery-situation"></div>' +
      (node.outcome
        ? `<div class="tr-mystery-outcome tr-mystery-${node.outcome}"></div>`
        : '<div class="tr-mystery-choices"></div>');

    this.bodyEl.querySelector(".tr-mystery-situation").textContent = node.situation || "";

    if (node.outcome) {
      const out = this.bodyEl.querySelector(".tr-mystery-outcome");
      out.textContent =
        node.text || (node.outcome === "solved" ? this.words.solved : this.words.deadend);
      if (node.outcome === "deadend") {
        const back = document.createElement("button");
        back.type = "button";
        back.className = "tr-mystery-back";
        back.textContent = this.words.back;
        back.addEventListener("click", () => this.goto(node.back || this.def.start));
        out.appendChild(back);
      }
      if (node.outcome === "solved" && !this.solved) {
        this.solved = true;
        this.saveSolved();
        this.badgeEl.textContent = this.words.solved_badge;
        this.badgeEl.classList.add("tr-term-steps-ok");
      }
    } else {
      const wrap = this.bodyEl.querySelector(".tr-mystery-choices");
      (node.choices || []).forEach((c) => {
        const b = document.createElement("button");
        b.type = "button";
        b.className = "tr-mystery-choice";
        b.textContent = c.label;
        b.addEventListener("click", () => this.goto(c.goto));
        wrap.appendChild(b);
      });
    }
  }
}

export function mountMystery(el) {
  const id = el.getAttribute("data-mystery");
  if (!id) return;
  fetch(`/mysteries/${id}.json`)
    .then((r) => r.json())
    .then((def) => new MysteryRunner(el, def).render())
    .catch(() => {
      el.classList.add("tr-challenge");
      el.textContent = uiStrings("mystery", ENGLISH).load_failed;
    });
}
