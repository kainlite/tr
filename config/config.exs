# This file is responsible for configuring your applicationconfig
# and its dependencies with the aid of the Config module.
#
# This configuration file is loaded before any dependency and
# is restricted to this project.

# General application configuration
import Config

config :tr,
  ecto_repos: [Tr.Repo]

# Configures the endpoint
config :tr, TrWeb.Endpoint,
  adapter: Bandit.PhoenixAdapter,
  url: [host: "localhost"],
  render_errors: [
    formats: [html: TrWeb.ErrorHTML, json: TrWeb.ErrorJSON],
    layout: false
  ],
  pubsub_server: Tr.PubSub,
  live_view: [signing_salt: "XF0oI1yw"]

# Mark session/remember-me cookies as Secure only where the site is served over
# HTTPS. Overridden to true in prod (which also sets force_ssl); dev/test serve
# over plain HTTP so it stays false there.
config :tr, secure_cookies: false

# Where contact form submissions are delivered. Production overrides this from
# the CONTACT_EMAIL environment variable in runtime.exs.
config :tr, contact_email: "contact@example.com"

# Contact form abuse controls: submissions faster than this after page load are
# treated as bots, and the limiter caps messages per client address and overall
# per hour and node.
config :tr, contact_min_fill_ms: 3_000
config :tr, contact_rate_limit: [per_ip: 3, global: 30]

config :tr, TrWeb.Endpoint,
  render_errors: [
    view: TrWeb.ErrorView,
    accepts: ~w(html),
    root_layout: {TrWeb.ErrorHTML, :root}
  ]

# Configures the mailer
#
# By default it uses the "Local" adapter which stores the emails
# locally. You can see the emails in your browser, at "/dev/mailbox".
#
# For production it's recommended to configure a different adapter
# at the `config/runtime.exs`.
config :tr, Tr.Mailer, adapter: Swoosh.Adapters.Local

# Configure esbuild (the version is required)
#
# js/theme.js is a second, tiny entry: the layouts load it render-blocking in <head> to set the
# theme before the first paint, so it is built, watched and digested with app.js.
config :esbuild,
  version: "0.17.11",
  default: [
    args:
      ~w(js/app.js js/theme.js --bundle --target=es2017 --outdir=../priv/static/assets --external:/fonts/* --external:/images/*),
    cd: Path.expand("../assets", __DIR__),
    env: %{"NODE_PATH" => Path.expand("../deps", __DIR__)}
  ],
  # Heavy, lazily-loaded bundle for the v86 (real Linux VM) challenge runner.
  # Loaded on demand only on pages with a v86-mode challenge.
  v86: [
    args:
      ~w(js/challenges/v86.js --bundle --target=es2017 --format=iife --outfile=../priv/static/assets/v86-runner.js),
    cd: Path.expand("../assets", __DIR__),
    env: %{"NODE_PATH" => Path.expand("../deps", __DIR__)}
  ]

# Configure tailwind (the version is required)
config :tailwind,
  version: "3.4.0",
  default: [
    args: ~w(
      --config=tailwind.config.js
      --input=css/app.css
      --output=../priv/static/assets/app.css
    ),
    cd: Path.expand("../assets", __DIR__)
  ]

# Configures Elixir's Logger
# config :remote_ip, debug: true

config :logger, :console,
  format: "$time $metadata $message\n",
  metadata: [:request_id, :remote_ip]

# Use Jason for JSON parsing in Phoenix
config :phoenix, :json_library, Jason

# Locale
config :tr, TrWeb.Gettext, locales: ~w(en es), default_locale: "en"

config :tr, Tr.Scheduler,
  jobs: [
    # Every 30 minutes
    {"*/30 * * * *", {Tr.Tracker, :start, []}},
    # Every 15 minutes
    {"*/15 * * * *", {Tr.Approver, :start, []}},
    # No post is sponsor-only, so the GitHub sponsors fetch (Tr.Sponsors) is off.
    # To bring the feature back, flag a post `sponsored: true` and re-add
    # {"*/5 * * * *", {Tr.Sponsors, :start, []}} here.
    # Every 30 minutes — track new posts for cross-posting
    {"*/30 * * * *", {Tr.CrossPoster, :start, []}}
  ]

config :tr, metrics_port: 9091

# OpenTelemetry
config :opentelemetry,
  resource: [service: [name: "tr", version: "0.1.0"]],
  span_processor: :batch,
  traces_exporter: :otlp

# Import environment specific config. This must remain at the bottom
# of this file so it overrides the configuration defined above.
import_config "#{config_env()}.exs"
