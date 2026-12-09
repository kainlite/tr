// Design tokens for consumers that draw on a canvas instead of styling the DOM:
// xterm.js (the real-Linux terminal) and the track certificate. The tokens are
// OKLCH, which not every canvas parses, so each one is painted onto a 1x1
// canvas and read back as hex.

let probe = null;

// Paints a CSS colour and returns it as hex, or null when the canvas cannot
// parse it: an invalid fillStyle is ignored, so the marker value stays put.
function paint(value) {
  if (!probe) {
    const canvas = document.createElement("canvas");
    canvas.width = canvas.height = 1;
    probe = canvas.getContext("2d", { willReadFrequently: true });
  }
  probe.fillStyle = "transparent";
  const unset = probe.fillStyle;
  probe.fillStyle = value;
  if (!value || probe.fillStyle === unset) return null;
  probe.clearRect(0, 0, 1, 1);
  probe.fillRect(0, 0, 1, 1);
  const [r, g, b] = probe.getImageData(0, 0, 1, 1).data;
  return "#" + [r, g, b].map((c) => c.toString(16).padStart(2, "0")).join("");
}

// The computed colour of a token. `palette` is a class to resolve it under,
// such as "dark" for the Night palette whatever the page currently shows.
export function tokenColour(name, palette) {
  const host = document.createElement("span");
  if (palette) host.className = palette;
  host.style.display = "none";
  const el = document.createElement("span");
  el.style.color = `var(${name})`;
  host.appendChild(el);
  document.body.appendChild(host);
  const value = getComputedStyle(el).color;
  host.remove();
  return value;
}

// The token as hex, or null when this browser's canvas cannot read it.
export function tokenHex(name, palette) {
  return paint(tokenColour(name, palette));
}

export function tokenValue(name) {
  return getComputedStyle(document.documentElement).getPropertyValue(name).trim();
}
