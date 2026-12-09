// Cmd/Ctrl-K command palette: quick navigation, post search, and theme/language
// toggles. Post titles come from a small JSON index embedded in the layout, so
// search is instant and client-side; the palette's own words come from another
// JSON block the layout renders through Gettext, so they follow the page's language.

function readJson(id) {
  try {
    const el = document.getElementById(id);
    return el ? JSON.parse(el.textContent) : null;
  } catch (_e) {
    return null;
  }
}

const ENGLISH = {
  title: "Command palette",
  placeholder: "Jump to a page, lab, or post…",
  close: "Close",
  navigate: "navigate",
  open: "open",
  dismiss: "close",
  empty: "No results",
  post: "post",
  lab: "lab",
  home: "Home",
  products: "Products",
  blog: "Blog",
  search: "Search posts",
  tags: "Tags",
  labs: "Labs",
  about: "About",
  contact: "Contact",
  privacy: "Privacy",
  rss: "RSS feed",
  theme: "Toggle light / dark theme",
  language: "Switch to Spanish (ES)",
};

function escapeHtml(s) {
  return String(s)
    .replace(/&/g, "&amp;")
    .replace(/</g, "&lt;")
    .replace(/>/g, "&gt;")
    .replace(/"/g, "&quot;");
}

export function initPalette() {
  const locale = (location.pathname.match(/^\/(en|es)(?:\/|$)/) || [])[1] || "en";
  const t = { ...ENGLISH, ...((readJson("tr-ui-strings") || {}).palette || {}) };

  // The nav's destinations in its order (home, products, blog, labs, about, contact), with the
  // blog's search and tags beside it and the lesser pages after the labs tracks.
  const pages = [
    { label: t.home, kind: "nav", url: `/${locale}`, icon: "~" },
    { label: t.products, kind: "nav", url: `/${locale}#products`, icon: "◇" },
    { label: t.blog, kind: "nav", url: `/${locale}/blog`, icon: "≡" },
    { label: t.search, kind: "nav", url: `/${locale}/blog/search`, icon: "⌕" },
    { label: t.tags, kind: "nav", url: `/${locale}/blog/tags`, icon: "#" },
    { label: t.labs, kind: "nav", url: `/${locale}/labs`, icon: "λ" },
  ];
  const morePages = [
    { label: t.about, kind: "nav", url: `/${locale}/about`, icon: "@" },
    { label: t.contact, kind: "nav", url: `/${locale}/contact`, icon: "→" },
    { label: t.privacy, kind: "nav", url: `/${locale}/privacy`, icon: "§" },
    { label: t.rss, kind: "nav", url: `/${locale}/index.xml`, icon: "»" },
  ];
  const toggles = [
    { label: t.theme, kind: "theme", icon: "◐" },
    { label: t.language, kind: "lang", icon: "⇄" },
  ];

  // Learning tracks, injected by the layout, deep-link into /labs.
  const labs = (readJson("tr-labs-index") || []).map((track) => ({
    label: track.t,
    kind: "lab",
    url: track.u,
    icon: track.icon || "λ",
  }));

  const actions = [...pages, ...labs, ...morePages, ...toggles];

  const posts = (readJson("tr-post-index") || []).map((post) => ({
    label: post.t,
    kind: "post",
    url: post.u,
    icon: "›",
  }));

  const root = document.createElement("div");
  root.className = "tr-palette";
  root.hidden = true;
  root.innerHTML = `
    <div class="tr-palette-backdrop" data-role="backdrop"></div>
    <div class="tr-palette-box" data-role="box" role="dialog" aria-modal="true" aria-label="${escapeHtml(t.title)}">
      <div class="tr-palette-field">
        <input class="tr-palette-input" data-role="input" type="text"
               role="combobox" aria-expanded="true" aria-controls="tr-palette-list"
               aria-autocomplete="list" aria-label="${escapeHtml(t.title)}"
               placeholder="${escapeHtml(t.placeholder)}"
               maxlength="120" autocomplete="off" autocapitalize="off" spellcheck="false" />
        <button class="tr-palette-close" data-role="close" type="button" aria-label="${escapeHtml(t.close)}">
          <kbd>esc</kbd>
        </button>
      </div>
      <ul class="tr-palette-list" id="tr-palette-list" role="listbox" data-role="list"></ul>
      <p class="tr-palette-empty" data-role="empty" role="status" hidden></p>
      <p class="tr-palette-hints" aria-hidden="true">
        <span><kbd>↑</kbd><kbd>↓</kbd> ${escapeHtml(t.navigate)}</span>
        <span><kbd>↵</kbd> ${escapeHtml(t.open)}</span>
        <span><kbd>esc</kbd> ${escapeHtml(t.dismiss)}</span>
      </p>
    </div>`;
  document.body.appendChild(root);

  const box = root.querySelector('[data-role="box"]');
  const input = root.querySelector('[data-role="input"]');
  const list = root.querySelector('[data-role="list"]');
  const empty = root.querySelector('[data-role="empty"]');
  const backdrop = root.querySelector('[data-role="backdrop"]');
  const closeButton = root.querySelector('[data-role="close"]');
  let results = [];
  let sel = 0;
  let open = false;
  let opener = null;

  function render() {
    const q = input.value.trim().toLowerCase();
    const acts = q ? actions.filter((a) => a.label.toLowerCase().includes(q)) : actions;
    const ps = q ? posts.filter((p) => p.label.toLowerCase().includes(q)).slice(0, 8) : [];
    results = [...acts, ...ps];
    sel = 0;
    list.innerHTML = results
      .map((r, i) => {
        const tag = r.kind === "post" ? t.post : r.kind === "lab" ? t.lab : "";
        return `<li class="tr-palette-item" id="tr-palette-option-${i}" role="option" aria-selected="false" data-i="${i}"><span class="tr-palette-icon" aria-hidden="true"></span><span class="tr-palette-label"></span><span class="tr-palette-tag">${escapeHtml(tag)}</span></li>`;
      })
      .join("");
    [...list.children].forEach((li, i) => {
      li.querySelector(".tr-palette-icon").textContent = results[i].icon;
      li.querySelector(".tr-palette-label").textContent = results[i].label;
    });
    list.hidden = results.length === 0;
    empty.hidden = results.length > 0;
    empty.textContent = results.length ? "" : t.empty;
    highlight();
  }

  function highlight() {
    [...list.children].forEach((li, i) => {
      const on = i === sel;
      li.classList.toggle("tr-palette-active", on);
      li.setAttribute("aria-selected", on ? "true" : "false");
    });
    const current = list.children[sel];
    if (current) {
      input.setAttribute("aria-activedescendant", current.id);
      current.scrollIntoView({ block: "nearest" });
    } else {
      input.removeAttribute("aria-activedescendant");
    }
  }

  function activate(item) {
    if (!item) return;
    close();
    if (item.kind === "theme") {
      window.dispatchEvent(new Event("toogle-darkmode"));
      return;
    }
    if (item.kind === "lang") {
      // The nav's language link already points at this page in the other language, query included.
      const link = document.querySelector("nav.lumen-nav__pill a[hreflang]");
      location.href = link ? link.href : `/${locale === "en" ? "es" : "en"}`;
      return;
    }
    location.href = item.url;
  }

  function setExpanded(value) {
    document
      .querySelectorAll("[data-open-palette]")
      .forEach((el) => el.setAttribute("aria-expanded", value ? "true" : "false"));
  }

  // While the palette is open, Escape closes it wherever focus is, and Tab only moves between the
  // input and the close button. The listener exists only while it is open.
  function onDocumentKey(e) {
    if (e.key === "Escape") {
      e.preventDefault();
      e.stopPropagation();
      close();
    } else if (e.key === "Tab") {
      // Two stops, so forwards and backwards both move to the other one.
      e.preventDefault();
      (document.activeElement === input ? closeButton : input).focus();
    }
  }

  function openPalette() {
    open = true;
    opener = document.activeElement;
    root.hidden = false;
    input.value = "";
    render();
    setExpanded(true);
    document.addEventListener("keydown", onDocumentKey, true);
    setTimeout(() => input.focus(), 0);
  }

  function close() {
    if (!open) return;
    open = false;
    root.hidden = true;
    setExpanded(false);
    document.removeEventListener("keydown", onDocumentKey, true);
    // Return focus to whatever opened the palette (the nav button or the page), as a dialog should.
    if (opener && opener.isConnected && typeof opener.focus === "function") opener.focus();
    opener = null;
  }

  input.addEventListener("input", render);
  input.addEventListener("keydown", (e) => {
    if (e.key === "ArrowDown") {
      e.preventDefault();
      sel = Math.min(results.length - 1, sel + 1);
      highlight();
    } else if (e.key === "ArrowUp") {
      e.preventDefault();
      sel = Math.max(0, sel - 1);
      highlight();
    } else if (e.key === "Enter") {
      e.preventDefault();
      activate(results[sel]);
    }
  });
  // A click on the panel's padding, the list or the hints keeps focus where it was instead of
  // dropping it to the page behind; the input and the close button still take focus as usual.
  box.addEventListener("mousedown", (e) => {
    if (!e.target.closest("input, button")) e.preventDefault();
  });
  // The pointer and the keyboard share one selection, so only one row ever reads as current.
  list.addEventListener("mousemove", (e) => {
    const li = e.target.closest("[data-i]");
    if (li && +li.dataset.i !== sel) {
      sel = +li.dataset.i;
      highlight();
    }
  });
  list.addEventListener("click", (e) => {
    const li = e.target.closest("[data-i]");
    if (li) activate(results[+li.dataset.i]);
  });
  backdrop.addEventListener("click", close);
  closeButton.addEventListener("click", close);

  document.addEventListener(
    "keydown",
    (e) => {
      if ((e.metaKey || e.ctrlKey) && (e.key === "k" || e.key === "K")) {
        e.preventDefault();
        open ? close() : openPalette();
      }
    },
    true,
  );

  // Let any element opt into opening the palette (e.g. the nav's "Search"
  // button). Delegated on document so it works on both LiveView and dead pages,
  // and survives live navigation without re-binding.
  document.addEventListener("click", (e) => {
    if (e.target.closest("[data-open-palette]")) {
      e.preventDefault();
      if (!open) openPalette();
    }
  });

  // Reflect the platform's modifier key in any palette shortcut hint.
  const plat =
    (navigator.userAgentData && navigator.userAgentData.platform) ||
    navigator.userAgent ||
    "";
  const isMac = /Mac|iPhone|iPad|iPod/.test(plat);
  const fillKbd = () =>
    document.querySelectorAll("[data-palette-kbd]").forEach((el) => {
      el.textContent = isMac ? "⌘K" : "Ctrl K";
    });
  fillKbd();
  // The nav is part of each LiveView's render, so joining a LiveView or navigating to one brings in a
  // fresh nav: an empty hint, and the trigger's aria-expanded as the server wrote it.
  window.addEventListener("phx:page-loading-stop", () => {
    fillKbd();
    setExpanded(open);
  });
}
