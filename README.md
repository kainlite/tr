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
index is at `/blog` and `/:locale/blog`.

Where it lives:

  * `PageController.home/2` (`lib/tr_web/controllers/page_controller.ex`) sets
    the page title, share description, canonical and hreflang links, and the
    `lumen-body` canvas class.
  * `lib/tr_web/controllers/page_html/home.html.heex` is the page.
  * `lib/tr_web/components/layouts/home.html.heex` is its layout: nav, flash
    messages, footer and the data the Cmd/Ctrl+K search palette reads.
  * `lib/tr/company.ex` (`Tr.Company`) holds the products, testimonials and the
    blog posts that back each principle.
  * `assets/css/tokens.css` defines the colour, type and spacing tokens (Day on
    `:root`, Night under `.dark`). `assets/css/home.css` styles the page and
    references only those tokens; the rules are scoped under `.lumen`, with one
    `.lumen-body` rule on `<body>` that sets the page canvas colour.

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

## Learn more

  * Official website: https://www.phoenixframework.org/
  * Guides: https://hexdocs.pm/phoenix/overview.html
  * Docs: https://hexdocs.pm/phoenix
  * Forum: https://elixirforum.com/c/phoenix-forum
  * Source: https://github.com/phoenixframework/phoenix

