// See the Tailwind configuration guide for advanced usage
// https://tailwindcss.com/docs/configuration

const plugin = require("tailwindcss/plugin");
const fs = require("fs");
const path = require("path");

module.exports = {
  content: ["./js/**/*.js", "../lib/*_web.ex", "../lib/*_web/**/*.*ex"],
  theme: {
    extend: {
      colors: {
        // Each Lumen colour resolves to its token in tokens.css, so Day and Night switch with the
        // .dark class; color-mix keeps opacity modifiers such as bg-lumen-paper/90 working.
        "lumen-paper": "color-mix(in oklch, var(--color-paper) calc(<alpha-value> * 100%), transparent)",
        "lumen-paper-2": "color-mix(in oklch, var(--color-paper-2) calc(<alpha-value> * 100%), transparent)",
        "lumen-paper-3": "color-mix(in oklch, var(--color-paper-3) calc(<alpha-value> * 100%), transparent)",
        "lumen-rule": "color-mix(in oklch, var(--color-rule) calc(<alpha-value> * 100%), transparent)",
        "lumen-control": "color-mix(in oklch, var(--color-control) calc(<alpha-value> * 100%), transparent)",
        "lumen-ink": "color-mix(in oklch, var(--color-ink) calc(<alpha-value> * 100%), transparent)",
        "lumen-ink-2": "color-mix(in oklch, var(--color-ink-2) calc(<alpha-value> * 100%), transparent)",
        "lumen-ink-3": "color-mix(in oklch, var(--color-ink-3) calc(<alpha-value> * 100%), transparent)",
        "lumen-accent": "color-mix(in oklch, var(--color-accent) calc(<alpha-value> * 100%), transparent)",
        "lumen-accent-ink": "color-mix(in oklch, var(--color-accent-ink) calc(<alpha-value> * 100%), transparent)",
        "lumen-danger": "color-mix(in oklch, var(--color-danger) calc(<alpha-value> * 100%), transparent)",
        "lumen-success": "color-mix(in oklch, var(--color-success) calc(<alpha-value> * 100%), transparent)",
        "lumen-warning": "color-mix(in oklch, var(--color-warning) calc(<alpha-value> * 100%), transparent)",
      },
      fontFamily: {
        display: ["var(--font-display)"],
        sans: ["var(--font-body)"],
        mono: ["var(--font-mono)"],
      },
    },
  },
  plugins: [
    require("@tailwindcss/forms"),
    // Allows prefixing tailwind classes with LiveView classes to add rules
    // only when LiveView classes are applied, for example:
    //
    //     <button class="phx-submit-loading:opacity-75">
    //
    plugin(({ addVariant }) =>
      addVariant("phx-no-feedback", [
        ".phx-no-feedback&",
        ".phx-no-feedback &",
      ]),
    ),
    plugin(({ addVariant }) =>
      addVariant("phx-submit-loading", [
        ".phx-submit-loading&",
        ".phx-submit-loading &",
      ]),
    ),

    // Embeds Hero Icons (https://heroicons.com) into your app.css bundle
    // See your `CoreComponents.icon/1` for more information.
    //
    plugin(function ({ matchComponents, theme }) {
      let iconsDir = path.join(__dirname, "../priv/hero_icons/optimized");
      let values = {};
      let icons = [
        ["", "/24/outline"],
        ["-solid", "/24/solid"],
        ["-mini", "/20/solid"],
      ];
      icons.forEach(([suffix, dir]) => {
        fs.readdirSync(path.join(iconsDir, dir)).map((file) => {
          let name = path.basename(file, ".svg") + suffix;
          values[name] = { name, fullPath: path.join(iconsDir, dir, file) };
        });
      });
      matchComponents(
        {
          hero: ({ name, fullPath }) => {
            let content = fs
              .readFileSync(fullPath)
              .toString()
              .replace(/\r?\n|\r/g, "");
            return {
              [`--hero-${name}`]: `url('data:image/svg+xml;utf8,${content}')`,
              "-webkit-mask": `var(--hero-${name})`,
              mask: `var(--hero-${name})`,
              "background-color": "currentColor",
              "vertical-align": "middle",
              display: "inline-block",
              width: theme("spacing.5"),
              height: theme("spacing.5"),
            };
          },
        },
        { values },
      );
    }),
  ],
};
