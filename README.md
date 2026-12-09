# TR

[![github](https://github.com/kainlite/tr/actions/workflows/coverage.yaml/badge.svg)](https://github.com/kainlite/tr/actions/workflows/coverage.yaml)
[![codecov](https://codecov.io/gh/kainlite/tr/branch/master/graph/badge.svg)](https://codecov.io/gh/kainlite/tr)

This is the source code for my blog, you can check it out [here](https://segfault.pw/blog)

# Development

To start your Phoenix server:

  * Install dependencies with `mix deps.get`
  * Create and migrate your database with `mix ecto.setup`
  * Start Phoenix endpoint with `mix phx.server` or inside IEx with `iex -S mix phx.server`
  * Start the dev PG instance `docker-compose up -d`.

Now you can visit [`localhost:4000`](http://localhost:4000) from your browser.

## Contact form

The site has no public email address; visitors reach the author through the
form at `/contact` (also `/en/contact` and `/es/contact`). Submissions are
validated and forwarded through the configured Swoosh mailer with `Reply-To`
set to the sender, so answering the email replies to the visitor directly.

Abuse controls, all in-process and without third-party captchas:

  * a hidden honeypot field and a minimum time between page load and submit
    (`config :tr, :contact_min_fill_ms`, default 3 seconds); bots that trip
    either get a fake success and nothing is sent
  * per-client-address and global hourly caps enforced by `Tr.RateLimiter`
    (`config :tr, :contact_rate_limit`, default 3 per address and 30 overall
    per node per hour)

Configuration:

  * `CONTACT_EMAIL` (production, required): destination address for the
    messages. It is deliberately not in the repository; when unset the form
    still renders but every submission fails with a generic error and a log
    line. Development and test deliver to `contact@example.com` (dev uses the
    local Swoosh mailbox at `/dev/mailbox`).
  * `BREVO_API_KEY` (production): API key for the Brevo adapter that sends
    all outgoing email.

## Company home page

`/`, `/en` and `/es` render the Segfault company page, not the blog. The blog
index is at `/blog` and `/:locale/blog`. Any other single segment (`/fr`,
`/no-such-page`) is the site's 404 page with status 404.

Where it lives:

  * `PageController.home/2` (`lib/tr_web/controllers/page_controller.ex`) sets
    the page title, share description, canonical and hreflang links.
  * `lib/tr_web/controllers/page_html/home.html.heex` is the page, and
    `assets/css/home.css` holds the styles only it uses.
  * `lib/tr_web/components/layouts/home.html.heex` is its layout. It shares the
    nav, footer and palette data with every other page (see Design system).
  * `lib/tr/company.ex` (`Tr.Company`) holds the products, testimonials and the
    blog posts that back each principle.

Adding a product: add a map to `Tr.Company.products/0` (slug, name, audience,
description, url, cta, image, image dimensions, image alt text), put the
screenshot in `priv/static/images`, run `mix gettext.extract --merge`, and
translate the new entries in `priv/gettext/es/LC_MESSAGES/default.po`. The
image width and height must match the file; a test checks this. The grid
takes the new card without template changes.

Adding a testimonial: add a map (quote, name, role, company, product) to
`Tr.Company.testimonials/0`. The section is rendered only when the list is not
empty, so nothing shows until the first real entry exists. Never add a
placeholder.

Fonts (Instrument Serif, Geist, Geist Mono) are self-hosted in
`priv/static/fonts`. The Content Security Policy (`lib/tr_web/plugs/csp.ex`)
does not allow Google Fonts, so the fonts are served from this origin and no
font CDN may be added.

## Design system

Every page uses one look, "Lumen": a classical serif for headings, Geist for
text, Geist Mono for labels, a Day palette (light) and a Night palette (dark).

Tokens. `assets/css/tokens.css` is the only place a colour or a font face is
written down: Day on `:root`, Night under `.dark` (the theme toggle switches the
class). Everything else reads them: CSS through `var(--color-…)`, Tailwind
through the `lumen-*` colours and the `font-display`, `font-sans` and
`font-mono` families, scripts through the computed token at runtime
(`assets/js/challenges/tokens.js`), and output that cannot read CSS variables
(the labs badge and the notification emails)
through `TrWeb.Tokens`, which reads tokens.css when it compiles and gives hex
values and font stacks. A test (`theme_enforcement_test.exs`) fails on any hex
colour, `rgb()`/`hsl()`/`oklch()` literal, retired or palette Tailwind colour
class, or named font face anywhere else in `lib/`, `assets/css/` or
`assets/js/`.

The shell. `TrWeb.Layouts` renders the shared `lumen_nav/1` (the top pill),
`lumen_footer/1` and `lumen_palette_data/1` (the search palette's indexes and
the words scripts put on the page, translated). The language link goes to the
same page in the other language, query string included.

The kit. Pages are built from classes defined once in `assets/css/app.css`,
scoped under `.lumen`: `lumen-page`, `lumen-page-head`, `lumen-page-title`,
`lumen-page-lede`, `lumen-eyebrow`, `lumen-meta`, `lumen-btn` (and `--quiet`,
`--danger`, `--block`), `lumen-card`, `lumen-tag`, `lumen-rows`/`lumen-row`,
`lumen-field`, `lumen-label`, `lumen-input`, `lumen-error`, `lumen-table`,
`lumen-prose` for long-form text, and the column helpers `lumen-narrow`,
`lumen-reading`, `lumen-split` and `lumen-stack`. Kit classes reset their own
margins with a specificity that beats Tailwind margin utilities, so space them
with a wrapper or `gap`, not `mt-*` on the kit element.

Case. Titles, labels, nav and buttons are lowercase (by CSS, so the source text
and translations keep normal capitalisation); page ledes and running text keep
their source case everywhere except the home page, whose prose is lowercase.

The two exceptions to "tokens only":

  * the labs terminal (the scripted terminal, the real-Linux console and the
    debugging mystery) is a dark terminal in both palettes, with its own
    `--term-*` tokens, still defined in tokens.css and never under `.dark`;
  * third-party files are not edited: `assets/vendor/` and the vendored part of
    `assets/css/cookieconsent.css` (above its marker comment). The site's own
    block below the marker sets every CookieConsent variable from tokens.

Adding a token: add it to tokens.css in both palettes (`:root` and `.dark`), or
once in `:root` for a value that must not change with the palette. A text
colour must reach 4.5:1 on `--color-paper` and `--color-paper-2`, a control or
boundary colour 3:1; `--color-rule` is for decorative hairlines only. Add the
name to the token list in `home_assets_test.exs`, then use it through
`var(--…)`, a `lumen-*` Tailwind colour (add it to `assets/tailwind.config.js`
the same way as the others) or `TrWeb.Tokens`.

## Learn more

  * Official website: https://www.phoenixframework.org/
  * Guides: https://hexdocs.pm/phoenix/overview.html
  * Docs: https://hexdocs.pm/phoenix
  * Forum: https://elixirforum.com/c/phoenix-forum
  * Source: https://github.com/phoenixframework/phoenix

