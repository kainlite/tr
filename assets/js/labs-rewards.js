// Per-track rewards on /labs: a downloadable completion certificate (PNG,
// generated client-side) and an embeddable badge snippet. The rewards block is
// revealed by the LabProgress hook once a learning track is fully solved.

import { tokenColour, tokenHex } from "./challenges/tokens.js";
import { uiStrings } from "./ui-strings.js";

// The rewards' own words; the page's translated ones replace them (see ui-strings.js).
const ENGLISH = {
  copied: "✓ Copied markdown",
  copy_failed: "Copy failed",
  name_prompt: "Name to put on the certificate (optional):",
  cert_failed: "Could not generate the certificate image.",
  cert_title: "Certificate of Completion",
  cert_named: "has completed the",
  cert_unnamed: "Awarded for completing the",
  cert_track: "learning track",
};

const words = () => uiStrings("labs", ENGLISH);

let listening = false;

// Delegated on document and bound once: /labs is mostly reached by live navigation, which brings
// in a new #labs-root after this script ran, so a listener on the element would be left behind.
export function initLabRewards() {
  if (listening) return;
  listening = true;
  document.addEventListener("click", (e) => {
    if (!(e.target instanceof Element) || !e.target.closest("#labs-root")) return;
    const cert = e.target.closest("[data-cert]");
    if (cert) return downloadCertificate(cert.dataset.trackTitle);
    const badge = e.target.closest("[data-copy-badge]");
    if (badge) return copyBadge(badge);
  });
}

function flash(btn, msg) {
  const orig = btn.textContent;
  btn.textContent = msg;
  setTimeout(() => {
    btn.textContent = orig;
  }, 1300);
}

function copyBadge(btn) {
  const url = `${location.origin}/labs/badge/${btn.dataset.trackSlug}.svg`;
  const md = `[![${btn.dataset.trackTitle}](${url})](${location.origin}/labs)`;
  const w = words();
  navigator.clipboard.writeText(md).then(
    () => flash(btn, w.copied),
    () => flash(btn, w.copy_failed),
  );
}

function esc(s) {
  return String(s).replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;");
}

// The certificate is drawn in the Night palette whichever one the page shows,
// like the embeddable badge. An SVG rendered as an image cannot load the site's
// web fonts, so it uses the generic serif and monospace families.
function certColours() {
  const night = (token) => {
    const value = tokenColour(token, "dark");
    return tokenHex(token, "dark") || value;
  };
  return {
    paper: night("--color-paper"),
    rule: night("--color-rule"),
    ink: night("--color-ink"),
    ink2: night("--color-ink-2"),
    ink3: night("--color-ink-3"),
    accent: night("--color-accent"),
  };
}

function certSvg(title, name) {
  const c = certColours();
  const w = words();
  const date = new Date().toLocaleDateString(undefined, {
    year: "numeric",
    month: "long",
    day: "numeric",
  });
  const shift = name ? 0 : -55;
  const nameBlock = name
    ? `<text x="600" y="395" fill="${c.ink}" font-family="serif" font-size="52" text-anchor="middle">${esc(name)}</text>`
    : "";
  return `<svg xmlns="http://www.w3.org/2000/svg" width="1200" height="850" viewBox="0 0 1200 850">
    <rect width="1200" height="850" fill="${c.paper}"/>
    <rect x="28" y="28" width="1144" height="794" fill="none" stroke="${c.rule}" stroke-width="2" rx="16"/>
    <text x="600" y="170" fill="${c.accent}" font-family="monospace" font-size="26" letter-spacing="5" text-anchor="middle">${esc("SegFault Labs".toUpperCase())}</text>
    <text x="600" y="285" fill="${c.ink}" font-family="serif" font-size="60" text-anchor="middle">${esc(w.cert_title)}</text>
    ${nameBlock}
    <text x="600" y="${475 + shift}" fill="${c.ink2}" font-family="sans-serif" font-size="24" text-anchor="middle">${esc(name ? w.cert_named : w.cert_unnamed)}</text>
    <text x="600" y="${555 + shift}" fill="${c.ink}" font-family="serif" font-size="56" text-anchor="middle">${esc(title)}</text>
    <text x="600" y="${610 + shift}" fill="${c.ink2}" font-family="sans-serif" font-size="24" text-anchor="middle">${esc(w.cert_track)}</text>
    <text x="600" y="760" fill="${c.ink3}" font-family="monospace" font-size="18" letter-spacing="3" text-anchor="middle">${esc(`${date}  ·  segfault.pw/labs`.toUpperCase())}</text>
  </svg>`;
}

// The longest name drawn on the certificate; longer ones would run off its 1200px width.
const MAX_NAME = 40;

// What the visitor typed, made fit to draw: control characters removed, trimmed, and capped at
// MAX_NAME characters (counted as code points, so an emoji is never cut in half).
export function certificateName(raw) {
  const cleaned = String(raw || "")
    .replace(/[\u0000-\u001F\u007F-\u009F]/g, "")
    .trim();
  return Array.from(cleaned).slice(0, MAX_NAME).join("").trim();
}

function downloadCertificate(title) {
  const w = words();
  const name = certificateName(window.prompt(w.name_prompt, ""));
  // A data: URL, because the site's CSP allows data: images but not blob: ones.
  const url = "data:image/svg+xml;charset=utf-8," + encodeURIComponent(certSvg(title, name));
  const img = new Image();
  img.onload = () => {
    const canvas = document.createElement("canvas");
    canvas.width = 1200;
    canvas.height = 850;
    canvas.getContext("2d").drawImage(img, 0, 0, 1200, 850);
    canvas.toBlob((blob) => {
      const a = document.createElement("a");
      a.href = URL.createObjectURL(blob);
      a.download =
        "segfault-labs-" +
        title
          .toLowerCase()
          .replace(/[^a-z0-9]+/g, "-")
          .replace(/^-|-$/g, "") +
        "-certificate.png";
      document.body.appendChild(a);
      a.click();
      a.remove();
    });
  };
  img.onerror = () => window.alert(w.cert_failed);
  img.src = url;
}
