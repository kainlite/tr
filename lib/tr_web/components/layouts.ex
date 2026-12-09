defmodule TrWeb.Layouts do
  use TrWeb, :html

  embed_templates "layouts/*"

  @doc """
  The site's navigation: a centred pill with the wordmark, the sections, the
  search palette, the language switch and the theme toggle. On the home page
  `home` makes Products an in-page anchor; elsewhere it links to the home
  page's products section.
  """
  attr :locale, :string, required: true
  attr :other_locale, :string, required: true
  attr :other_locale_path, :string, required: true
  attr :current_path, :string, default: nil, doc: "marks the current section with aria-current"
  attr :home, :boolean, default: false

  def lumen_nav(assigns) do
    assigns = assign(assigns, :section, section(assigns.current_path))

    ~H"""
    <header class="lumen-nav">
      <nav class="lumen-nav__pill" aria-label={gettext("Main")}>
        <.link navigate={~p"/#{@locale}"} class="lumen-nav__brand">segfault</.link>
        <a href={if @home, do: "#products", else: ~p"/#{@locale}" <> "#products"}>
          {gettext("Products")}
        </a>
        <.link navigate={~p"/#{@locale}/blog"} aria-current={@section == :blog && "page"}>
          {gettext("Blog")}
        </.link>
        <.link navigate={~p"/#{@locale}/labs"} aria-current={@section == :labs && "page"}>
          {gettext("Labs")}
        </.link>
        <.link navigate={~p"/#{@locale}/about"} aria-current={@section == :about && "page"}>
          {gettext("About")}
        </.link>
        <.link navigate={~p"/#{@locale}/contact"} aria-current={@section == :contact && "page"}>
          {gettext("Contact")}
        </.link>
        <button
          type="button"
          data-open-palette
          aria-keyshortcuts="Meta+K Control+K"
          aria-haspopup="dialog"
          aria-expanded="false"
          phx-mounted={JS.ignore_attributes(["aria-expanded"])}
        >
          {gettext("Search")}
          <kbd
            id="nav-palette-kbd"
            class="lumen-nav__kbd"
            data-palette-kbd
            phx-update="ignore"
            aria-hidden="true"
          ></kbd>
        </button>
        <a href={@other_locale_path} hreflang={@other_locale} lang={@other_locale}>
          {String.upcase(@other_locale)}
        </a>
        <button type="button" phx-click={JS.dispatch("toogle-darkmode")}>
          {gettext("Theme")}
        </button>
      </nav>
    </header>
    """
  end

  @doc """
  The site's footer: the statement, then one line of links. A signed-in
  visitor always sees their email (to settings) and log out, and an admin the
  dashboard; `show_auth_links` only decides whether a signed-out visitor is
  offered log in and register.
  """
  attr :locale, :string, required: true
  attr :other_locale, :string, required: true
  attr :other_locale_path, :string, required: true
  attr :current_user, :any, default: nil
  attr :show_auth_links, :boolean, default: true

  def lumen_footer(assigns) do
    ~H"""
    <footer class="lumen-foot">
      <p class="lumen-foot__statement">
        {gettext("Know how the system works before you ship it.")}
      </p>
      <p class="lumen-foot__line">
        <span>segfault.pw</span>
        <.link navigate={~p"/#{@locale}/blog"}>{gettext("Blog")}</.link>
        <a href={~p"/#{@locale}/blog/tags"}>{gettext("Tags")}</a>
        <a href={~p"/#{@locale}/index.xml"}>RSS</a>
        <a href="https://github.com/segfaultpw" rel="noopener">GitHub</a>
        <.link navigate={~p"/#{@locale}/contact"}>{gettext("Contact")}</.link>
        <a href={~p"/#{@locale}/privacy"}>{gettext("Privacy")}</a>
        <.link
          id="cookie-consent-preferences"
          phx-update="ignore"
          data-cc="show-preferencesModal"
        >
          {gettext("Cookies")}
        </.link>
        <a href={@other_locale_path} hreflang={@other_locale} lang={@other_locale}>
          {language_name(@other_locale)}
        </a>
        <.link
          :if={@current_user && @current_user.admin}
          href={~p"/admin/dashboard?comments=unapproved"}
        >
          {gettext("Dashboard")}
        </.link>
        <.link
          :if={@current_user}
          href={~p"/#{@locale}/users/settings"}
          class="lumen-foot__email"
        >
          {@current_user.email}
        </.link>
        <.link :if={@current_user} href={~p"/users/log_out"} method="delete">
          {gettext("Log out")}
        </.link>
        <.link :if={!@current_user && @show_auth_links} href={~p"/#{@locale}/users/log_in"}>
          {gettext("Log in")}
        </.link>
        <.link :if={!@current_user && @show_auth_links} href={~p"/#{@locale}/users/register"}>
          {gettext("Register")}
        </.link>
      </p>
    </footer>
    """
  end

  @doc """
  The JSON blocks the scripts read: every post in the locale and the labs
  tracks for the search palette (`assets/js/palette.js`), and the words the
  scripts build into markup (the palette, the real-Linux terminal), in the
  page's language.
  """
  attr :locale, :string, required: true

  def lumen_palette_data(assigns) do
    posts =
      for p <- Tr.Blog.posts(assigns.locale),
          do: %{t: p.title, u: "/#{assigns.locale}/blog/#{p.id}"}

    tracks =
      for t <- Tr.Labs.tracks(),
          do: %{t: t.title, u: "/#{assigns.locale}/labs#track-#{t.slug}", icon: t.icon}

    assigns =
      assigns
      |> assign(:posts_json, Jason.encode!(posts, escape: :html_safe))
      |> assign(:tracks_json, Jason.encode!(tracks, escape: :html_safe))
      |> assign(:strings_json, Jason.encode!(ui_strings(assigns.locale), escape: :html_safe))

    ~H"""
    <script type="application/json" id="tr-post-index">
      <%= raw(@posts_json) %>
    </script>
    <script type="application/json" id="tr-labs-index">
      <%= raw(@tracks_json) %>
    </script>
    <script type="application/json" id="tr-ui-strings">
      <%= raw(@strings_json) %>
    </script>
    """
  end

  @doc """
  The words the scripts put on the page, translated for `locale`: the search
  palette (`assets/js/palette.js`), the code copy buttons and the dashboard's
  copy button (`assets/js/app.js`), the real-Linux terminal
  (`assets/js/challenges/v86.js`), the scripted challenges
  (`assets/js/challenges/scripted.js` and `index.js`), the debugging mysteries
  (`assets/js/mystery.js`) and the labs rewards (`assets/js/labs-rewards.js`).
  Each script keeps the English words as its fallback. `{name}` marks a value
  the script fills in.
  """
  def ui_strings(locale) do
    Gettext.with_locale(TrWeb.Gettext, TrWeb.Locale.normalize(locale), fn ->
      %{
        palette: %{
          title: gettext("Command palette"),
          placeholder: gettext("Jump to a page, lab, or post…"),
          close: gettext("Close"),
          navigate: gettext("navigate"),
          open: gettext("open"),
          dismiss: gettext("close"),
          empty: gettext("No results"),
          post: gettext("post"),
          lab: gettext("lab"),
          home: gettext("Home"),
          products: gettext("Products"),
          blog: gettext("Blog"),
          search: gettext("Search posts"),
          tags: gettext("Tags"),
          labs: gettext("Labs"),
          about: gettext("About"),
          contact: gettext("Contact"),
          privacy: gettext("Privacy"),
          rss: gettext("RSS feed"),
          theme: gettext("Toggle light / dark theme"),
          language: language_switch_label(TrWeb.Locale.normalize(locale))
        },
        code: %{
          copy: gettext("Copy Code"),
          copied: gettext("Code Copied"),
          failed: gettext("Copy failed"),
          html_copied: gettext("Copied!")
        },
        terminal: terminal_strings(),
        challenge: challenge_strings(),
        mystery: mystery_strings(),
        labs: labs_strings()
      }
    end)
  end

  defp terminal_strings do
    %{
      use: gettext("Click to use the terminal"),
      release: gettext("Press Esc twice to leave the terminal"),
      tip: gettext("real Linux, runs in your browser"),
      title: gettext("Real Linux shell"),
      start_buildroot: gettext("Start the Linux box (~10 MB, runs in your browser)"),
      start_alpine: gettext("Start the Linux box (Alpine + ssh & tools, runs in your browser)"),
      solved_badge: gettext("solved ✓"),
      vm_badge: gettext("real VM"),
      booting_badge: gettext("booting…"),
      ready_badge: gettext("ready"),
      verify: gettext("Verify"),
      hint: gettext("Hint"),
      reboot: gettext("Reboot"),
      downloading: gettext("Downloading the kernel and booting Linux…"),
      booting: gettext("Booting Linux…"),
      caching: gettext("Booting Linux… (cached {done} / {total} files)"),
      starting_lab: gettext("Starting the lab (ssh + tools)…"),
      already_solved:
        gettext(
          "This challenge is already solved, the box is a fresh throwaway, feel free to poke around."
        ),
      booted:
        gettext("Booted! This is a real Linux shell. Do the task above, then click Verify."),
      checking: gettext("Running the check inside the VM…"),
      correct: gettext("Correct, solved!"),
      not_solved: gettext("Not solved yet, check the task and try again."),
      rebooting: gettext("Rebooting…"),
      reboot_unsupported: gettext("Reboot not supported, reload the page to restart."),
      load_failed: gettext("Could not load the in-browser Linux runtime.")
    }
  end

  defp challenge_strings do
    %{
      title: gettext("Challenge"),
      input: gettext("terminal command input"),
      hint: gettext("Hint"),
      reset: gettext("Reset"),
      history: gettext("history"),
      help: gettext("type {help} for a hint"),
      already_solved: gettext("Challenge already solved."),
      solved_badge: gettext("solved ✓"),
      step: gettext("step {n} / {total}"),
      hint_line: gettext("hint: {hint}"),
      solved: gettext("Solved!"),
      not_quite: gettext("Not quite, that command doesn't satisfy this step."),
      complete: gettext("Challenge complete."),
      retry_short: gettext("type 'reset' to retry"),
      retry_long: gettext("solved, type 'reset' to try again"),
      load_failed: gettext("This interactive challenge could not be loaded."),
      v86_failed: gettext("The in-browser Linux environment could not be loaded."),
      mode_unavailable: gettext("Interactive mode \"{mode}\" is not available yet.")
    }
  end

  defp mystery_strings do
    %{
      title: gettext("Debugging mystery"),
      badge: gettext("mystery"),
      solved_badge: gettext("solved ✓"),
      restart: gettext("Start over"),
      tip: gettext("work the problem, pick your next move"),
      solved: gettext("Solved!"),
      deadend: gettext("That wasn't it."),
      back: gettext("← Back, try another angle"),
      load_failed: gettext("Could not load this debugging mystery.")
    }
  end

  defp labs_strings do
    %{
      copied: gettext("✓ Copied markdown"),
      copy_failed: gettext("Copy failed"),
      name_prompt: gettext("Name to put on the certificate (optional):"),
      cert_failed: gettext("Could not generate the certificate image."),
      cert_title: gettext("Certificate of Completion"),
      cert_named: gettext("has completed the"),
      cert_unnamed: gettext("Awarded for completing the"),
      cert_track: gettext("learning track")
    }
  end

  defp language_switch_label("es"), do: gettext("Switch to English (EN)")
  defp language_switch_label(_locale), do: gettext("Switch to Spanish (ES)")

  defp section(nil), do: nil

  defp section(path) do
    case path |> String.split("/", trim: true) |> drop_locale() do
      ["blog" | _] -> :blog
      ["labs" | _] -> :labs
      ["about" | _] -> :about
      ["contact" | _] -> :contact
      _ -> nil
    end
  end

  defp drop_locale([locale | rest] = segments) do
    if locale in TrWeb.Locale.locales(), do: rest, else: segments
  end

  defp drop_locale([]), do: []

  defp html_lang, do: shell_locale()

  # The app layout reads the locale from Gettext (set by TrWeb.Plugs.Locale or
  # TrWeb.RestoreLocale) instead of an assign, because LiveViews do not carry
  # the plug's assigns; calls with no assigns are evaluated once per mount.
  defp shell_locale, do: TrWeb.Locale.normalize(Gettext.get_locale(TrWeb.Gettext))
  defp shell_other_locale, do: TrWeb.Locale.other(shell_locale())

  defp language_name("es"), do: "Español"
  defp language_name(_locale), do: "English"
end
