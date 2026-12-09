// Scripted challenge runner.
//
// A lightweight, guided terminal: the learner types commands, each is matched
// against the current step's expected pattern(s), and on a match we print canned
// output and advance. No real execution, ideal for "learn the command" tutorials.
// Real execution is handled by the (heavier) v86 runner.

import { recordSolve } from "./activity.js";
import { fill, uiStrings } from "../ui-strings.js";

const STORAGE_PREFIX = "tr:challenge:";

// The runner's own words; the page's translated ones replace them (see ui-strings.js).
const ENGLISH = {
  title: "Challenge",
  input: "terminal command input",
  hint: "Hint",
  reset: "Reset",
  history: "history",
  help: "type {help} for a hint",
  already_solved: "Challenge already solved.",
  solved_badge: "solved ✓",
  step: "step {n} / {total}",
  hint_line: "hint: {hint}",
  solved: "Solved!",
  not_quite: "Not quite, that command doesn't satisfy this step.",
  complete: "Challenge complete.",
  retry_short: "type 'reset' to retry",
  retry_long: "solved, type 'reset' to try again",
};

function asRegexList(match) {
  const list = Array.isArray(match) ? match : [match];
  return list.filter(Boolean).map((src) => new RegExp(src, "i"));
}

function allMatch(input, patterns) {
  return patterns.every((re) => re.test(input));
}

function escapeHtml(s) {
  return String(s)
    .replace(/&/g, "&amp;")
    .replace(/</g, "&lt;")
    .replace(/>/g, "&gt;")
    .replace(/"/g, "&quot;");
}

export class ScriptedRunner {
  constructor(el, def) {
    this.el = el;
    this.def = def;
    this.steps = def.steps || [];
    this.storageKey = STORAGE_PREFIX + def.id;
    const saved = this.load();
    this.stepIndex = saved.solved ? this.steps.length : saved.step || 0;
    this.solved = !!saved.solved;
    this.attempts = 0;
    this.history = [];
    this.histIndex = 0;
    this.words = uiStrings("challenge", ENGLISH);
  }

  load() {
    try {
      return JSON.parse(localStorage.getItem(this.storageKey)) || {};
    } catch (_e) {
      return {};
    }
  }

  save() {
    try {
      localStorage.setItem(
        this.storageKey,
        JSON.stringify({ step: this.stepIndex, solved: this.solved }),
      );
    } catch (_e) {
      /* private mode / storage disabled */
    }
  }

  render() {
    const d = this.def;
    const w = this.words;
    const prompt = d.prompt || "$ ";
    this.el.classList.add("tr-challenge", "tr-scripted");
    this.el.innerHTML = `
      <div class="tr-term-bar">
        <span class="tr-term-name">${escapeHtml(d.title || w.title)}</span>
        <span class="tr-term-steps" data-role="steps"></span>
      </div>
      <div class="tr-term-progress"><span data-role="bar"></span></div>
      <div class="tr-term-task" data-role="instruction"></div>
      <div class="tr-term" data-role="term" aria-live="polite">
        <div class="tr-term-out" data-role="out"></div>
        <div class="tr-term-cur">
          <span class="tr-term-ps">${escapeHtml(prompt)}</span>
          <input class="tr-term-in" data-role="input" type="text" spellcheck="false"
                 autocapitalize="off" autocomplete="off" autocorrect="off"
                 aria-label="${escapeHtml(w.input)}" />
        </div>
      </div>
      <div class="tr-term-foot">
        <div class="tr-term-foot-btns">
          <button type="button" class="lumen-btn lumen-btn--quiet" data-role="hint">${escapeHtml(w.hint)}</button>
          <button type="button" class="lumen-btn lumen-btn--quiet" data-role="reset">${escapeHtml(w.reset)}</button>
        </div>
        <span class="tr-term-tip">↑ ↓ ${escapeHtml(w.history)} &middot; ${fill(escapeHtml(w.help), { help: "<b>help</b>" })}</span>
      </div>`;

    this.term = this.el.querySelector('[data-role="term"]');
    this.out = this.el.querySelector('[data-role="out"]');
    this.input = this.el.querySelector('[data-role="input"]');
    this.instructionEl = this.el.querySelector('[data-role="instruction"]');
    this.stepsEl = this.el.querySelector('[data-role="steps"]');
    this.barEl = this.el.querySelector('[data-role="bar"]');

    this.input.addEventListener("keydown", (e) => this.onKey(e));
    this.term.addEventListener("mousedown", (e) => {
      // let the user select output text; only focus when clicking empty space
      if (e.target === this.term || e.target === this.out || e.target.classList.contains("tr-term-cur")) {
        e.preventDefault();
        this.input.focus();
      }
    });
    this.el.querySelector('[data-role="hint"]').addEventListener("click", () => this.showHint());
    this.el.querySelector('[data-role="reset"]').addEventListener("click", () => this.reset());

    if (d.intro) this.print(d.intro, "muted");
    if (this.solved) {
      this.print(this.def.done || this.words.already_solved, "ok");
      this.markSolved();
    } else {
      this.printInstruction();
    }
    this.updateProgress();
  }

  print(text, kind) {
    const line = document.createElement("div");
    line.className = "tr-term-line" + (kind ? " tr-term-" + kind : "");
    line.textContent = text;
    this.out.appendChild(line);
    this.scrollDown();
  }

  scrollDown() {
    this.term.scrollTop = this.term.scrollHeight;
  }

  echo(cmd) {
    this.print((this.def.prompt || "$ ") + cmd, "cmd");
  }

  currentStep() {
    return this.steps[this.stepIndex];
  }

  updateProgress() {
    const total = this.steps.length || 1;
    const done = Math.min(this.stepIndex, total);
    this.barEl.style.width = Math.round((done / total) * 100) + "%";
    if (this.solved) {
      this.stepsEl.textContent = this.words.solved_badge;
      this.stepsEl.className = "tr-term-steps tr-term-steps-ok";
    } else {
      this.stepsEl.textContent = fill(this.words.step, {
        n: Math.min(this.stepIndex + 1, total),
        total,
      });
      this.stepsEl.className = "tr-term-steps";
    }
  }

  printInstruction() {
    const step = this.currentStep();
    if (!step) return;
    this.instructionEl.textContent = step.instruction;
  }

  showHint() {
    const step = this.currentStep();
    if (step && step.hint) this.print(fill(this.words.hint_line, { hint: step.hint }), "hint");
    this.input.focus();
  }

  onKey(e) {
    if (e.key === "Enter") {
      e.preventDefault();
      const v = this.input.value;
      this.input.value = "";
      if (v.trim()) {
        this.history.push(v);
        this.histIndex = this.history.length;
      }
      this.handle(v);
    } else if (e.key === "ArrowUp") {
      e.preventDefault();
      if (this.histIndex > 0) {
        this.histIndex--;
        this.input.value = this.history[this.histIndex] || "";
        this.moveCaretEnd();
      }
    } else if (e.key === "ArrowDown") {
      e.preventDefault();
      if (this.histIndex < this.history.length) {
        this.histIndex++;
        this.input.value = this.history[this.histIndex] || "";
        this.moveCaretEnd();
      }
    }
  }

  moveCaretEnd() {
    const len = this.input.value.length;
    requestAnimationFrame(() => this.input.setSelectionRange(len, len));
  }

  handle(raw) {
    const cmd = (raw || "").trim();
    if (!cmd) return;
    this.echo(cmd);

    if (cmd === "help") return this.showHint();
    if (cmd === "clear") {
      this.out.innerHTML = "";
      return;
    }
    if (cmd === "reset") return this.reset();
    if (this.solved) return;

    const step = this.currentStep();
    if (!step) return;

    if (allMatch(cmd, asRegexList(step.match))) {
      this.attempts = 0;
      if (step.success) this.print(step.success, "ok");
      this.stepIndex += 1;
      this.save();
      this.updateProgress();
      if (this.stepIndex >= this.steps.length) {
        this.print(this.def.done || this.words.solved, "ok");
        this.solved = true;
        this.save();
        recordSolve(this.def.id);
        this.markSolved();
      } else {
        this.printInstruction();
      }
    } else {
      this.attempts += 1;
      this.print(step.fail || this.words.not_quite, "err");
      if (this.attempts >= 2 && step.hint) {
        this.print(fill(this.words.hint_line, { hint: step.hint }), "hint");
      }
    }
  }

  markSolved() {
    this.solved = true;
    this.instructionEl.textContent = this.def.done || this.words.complete;
    this.instructionEl.classList.add("tr-term-task-ok");
    // A phone-width command line cannot show the long sentence whole, so it gets the short one.
    const narrow = window.matchMedia("(max-width: 40rem)").matches;
    this.input.setAttribute("placeholder", narrow ? this.words.retry_short : this.words.retry_long);
    this.el.classList.add("tr-solved");
    this.updateProgress();
  }

  reset() {
    this.solved = false;
    this.stepIndex = 0;
    this.attempts = 0;
    this.history = [];
    this.histIndex = 0;
    this.save();
    this.out.innerHTML = "";
    this.el.classList.remove("tr-solved");
    this.instructionEl.classList.remove("tr-term-task-ok");
    this.input.removeAttribute("placeholder");
    if (this.def.intro) this.print(this.def.intro, "muted");
    this.printInstruction();
    this.updateProgress();
    this.input.focus();
  }
}
