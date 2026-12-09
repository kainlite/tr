// The words scripts put on the page come from the JSON block the layout renders through Gettext
// (TrWeb.Layouts.ui_strings/1), in the page's language. Each caller passes its English words as
// the fallback, used when a page has no block or the block lacks a word.
export function uiStrings(section, fallback) {
  try {
    const el = document.getElementById("tr-ui-strings");
    const all = el ? JSON.parse(el.textContent) : null;
    return { ...fallback, ...((all && all[section]) || {}) };
  } catch (_e) {
    return { ...fallback };
  }
}

// Fills the `{name}` placeholders of a translated sentence. Gettext's own `%{name}` form would be
// interpolated on the server, where the values are not known yet.
export function fill(template, values) {
  return String(template).replace(/\{(\w+)\}/g, (match, key) =>
    Object.prototype.hasOwnProperty.call(values, key) ? String(values[key]) : match,
  );
}
