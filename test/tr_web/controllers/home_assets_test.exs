defmodule TrWeb.HomeAssetsTest do
  use TrWeb.ConnCase, async: true

  @fonts ~w(
    instrument-serif-latin-400.woff2
    instrument-serif-latin-ext-400.woff2
    geist-latin-wght.woff2
    geist-latin-ext-wght.woff2
    geist-mono-latin-wght.woff2
    geist-mono-latin-ext-wght.woff2
  )

  @tokens ~w(
    --font-display --font-body --font-mono
    --color-paper --color-paper-2 --color-paper-3 --color-rule --color-control
    --color-ink --color-ink-2 --color-ink-3
    --color-accent --color-accent-ink --color-grid --color-focus
    --color-danger --color-success --color-warning --color-plate
    --space-2xs --space-xs --space-sm --space-md --space-lg --space-xl
    --space-2xl --space-3xl --space-4xl
    --text-xs --text-sm --text-base --text-lg --text-xl --text-display
    --gutter --measure --rule-hair --ease-out --dur-fast
    --code-keyword --code-string --code-comment --code-number --code-title --code-attr --code-meta
  )

  @shell_classes ~w(
    lumen-body lumen-main lumen-nav lumen-nav__pill lumen-nav__brand
    lumen-foot lumen-foot__statement lumen-foot__line lumen-foot__email lumen-notice lumen-notice__title
    lumen-notice__body lumen-notice__close
  )

  @kit_classes ~w(
    lumen-page-title lumen-eyebrow lumen-btn lumen-btn--quiet lumen-card lumen-tag
    lumen-meta lumen-field lumen-input lumen-label lumen-error lumen-table lumen-checkbox
    lumen-actions lumen-page lumen-page-head lumen-page-lede lumen-feature lumen-feature__title
    lumen-feature__text lumen-row lumen-row__meta lumen-row__title lumen-row__tags lumen-tags
    lumen-note lumen-empty
    lumen-prose lumen-progress lumen-post lumen-post__layout lumen-post__head lumen-post__title
    lumen-post__meta lumen-post__hero lumen-post__hero--plate lumen-post__bar lumen-post__reactions lumen-react lumen-react--on
    lumen-share lumen-post__body lumen-post__rail lumen-toc lumen-toc__list lumen-toc__item
    lumen-toc__link lumen-toc-inline lumen-toc-inline__summary lumen-post__gate lumen-post__after lumen-post__section
    lumen-post__section-head lumen-post__section-title lumen-online lumen-online__dot
    lumen-post__signin lumen-post__sign lumen-comments lumen-comment lumen-comment--reply
    lumen-comment__avatar lumen-comment__main lumen-comment__head lumen-comment__name
    lumen-comment__body lumen-comment__body--held lumen-comment__action lumen-comment-form
    lumen-comment-form__reply lumen-comment-form__as lumen-code__bar lumen-code__lang lumen-code__copy
    lumen-narrow lumen-reading lumen-stack lumen-split lumen-split--even lumen-section-title
    lumen-hint lumen-link lumen-form lumen-btn--block lumen-btn__icon lumen-btn--danger lumen-oauth
    lumen-divider lumen-sections lumen-logo lumen-stats lumen-stat lumen-stat__value lumen-ranks
    lumen-status lumen-status--success lumen-status--danger lumen-status--warning lumen-addr
    lumen-nav__kbd lumen-table-scroll
  )

  @code_tokens ~w(--code-keyword --code-string --code-comment --code-number --code-title --code-attr --code-meta)

  @tailwind_colours ~w(
    paper paper-2 paper-3 rule control ink ink-2 ink-3 accent accent-ink danger success warning
  )

  for font <- @fonts do
    test "serves /fonts/#{font} as woff2", %{conn: conn} do
      conn = get(conn, "/fonts/#{unquote(font)}")

      assert response(conn, 200)
      assert "wOF2" <> _ = conn.resp_body
    end
  end

  test "tokens.css defines every design token" do
    css = File.read!("assets/css/tokens.css")

    for token <- @tokens do
      assert css =~ "#{token}:", "tokens.css does not define #{token}"
    end
  end

  test "tokens.css puts Day on :root and Night under .dark" do
    css = File.read!("assets/css/tokens.css")

    [before_dark, night] = String.split(css, ".dark {", parts: 2)
    [_, day] = String.split(before_dark, ":root {", parts: 2)

    assert day =~ "oklch(97% 0.008 265)"
    refute day =~ "oklch(13% 0.014 265)"
    assert night =~ "oklch(13% 0.014 265)"
    refute night =~ "oklch(97% 0.008 265)"
  end

  test "stylesheets load nothing from a font or asset CDN" do
    for file <- ~w(app.css tokens.css home.css highlight.css),
        host <- ~w(fonts.googleapis.com fonts.gstatic.com cdn.jsdelivr.net) do
      refute File.read!("assets/css/#{file}") =~ host, "#{file} references #{host}"
    end
  end

  for image <- ~w(sreagent-investigation.webp fretcade-player.webp og-home.png) do
    test "serves /images/#{image}", %{conn: conn} do
      conn = get(conn, "/images/#{unquote(image)}")

      assert response(conn, 200)
    end
  end

  describe "home.css" do
    setup do
      %{css: File.read!("assets/css/home.css")}
    end

    test "uses no raw colour values", %{css: css} do
      refute css =~ ~r/#[0-9a-fA-F]{3,8}\b/, "home.css contains a hex colour"

      for function <- ~w[rgb( rgba( hsl( hsla( oklch( color-mix(] do
        refute css =~ function, "home.css contains #{function})"
      end
    end

    test "every font-family comes from a token", %{css: css} do
      values =
        ~r/font-family:\s*([^;}]+)/
        |> Regex.scan(css, capture: :all_but_first)
        |> List.flatten()

      assert values != []

      for value <- values do
        assert String.starts_with?(String.trim(value), "var(--font-"),
               "font-family #{inspect(value)} is not a token"
      end
    end

    test "lowercases prose with text-transform", %{css: css} do
      assert css =~ "text-transform: lowercase"
    end

    test "every testimonial class the template emits has a rule", %{css: css} do
      template = File.read!("lib/tr_web/controllers/page_html/home.html.heex")

      emitted =
        ~r/class="(lumen-quote[^"\s]*)"/
        |> Regex.scan(template, capture: :all_but_first)
        |> List.flatten()
        |> Enum.uniq()
        |> Enum.sort()

      assert emitted == ["lumen-quote", "lumen-quote__text", "lumen-quote__who"]

      for class <- emitted do
        assert css =~ ~r/\.#{Regex.escape(class)}\s*[\s,{:]/, "home.css has no rule for .#{class}"
      end
    end

    test "keeps only home-page sections; shared building blocks live in app.css", %{css: css} do
      defined =
        css
        |> css_rules()
        |> Enum.flat_map(fn {selectors, _body} -> selectors end)

      for class <- @shell_classes ++ @kit_classes do
        offenders =
          Enum.filter(defined, &(&1 =~ ~r/^(\.lumen\s+)?[a-z]*\.#{Regex.escape(class)}(?![\w-])/))

        assert offenders == [], "home.css still defines .#{class}: #{inspect(offenders)}"
      end
    end

    test "every selector, including those inside @media, is scoped under .lumen", %{css: css} do
      assert unscoped_selectors(css) == []
    end

    test "testimonials keep the source capitalisation of the quote and the name", %{css: css} do
      for class <- ~w(lumen-quote__text lumen-quote__who) do
        [_, block] = Regex.run(~r/\n\.lumen \.#{class}\s*\{([^}]*)\}/, css)
        refute block =~ "text-transform", ".#{class} changes the case of a real person's words"
      end
    end

    test "the about link is a quiet button by class, not by element selector", %{
      conn: conn,
      css: css
    } do
      body = conn |> get(~p"/en") |> html_response(200)

      [about] = body |> Floki.parse_document!() |> Floki.find("section.lumen-about")

      assert [link] = Floki.find(about, "a[href='/en/about']")

      classes = link |> Floki.attribute("class") |> List.first() |> String.split()
      assert "lumen-btn" in classes
      assert "lumen-btn--quiet" in classes

      refute css =~ ".lumen-about a"
    end
  end

  describe "the scoping check" do
    test "accepts .lumen, its modifiers and selectors nested in @media" do
      css = """
      .lumen {
        color: var(--color-ink);
      }

      .lumen-body.lumen-body {
        background-color: var(--color-paper);
      }

      .lumen a,
      .lumen > p,
      .lumen:hover,
      .lumen_x,
      .lumen.dark {
        transition:
          color var(--dur-fast),
          opacity var(--dur-fast);
      }

      @media (max-width: 60rem) {
        .lumen .lumen-nav {
          position: static;
        }
      }
      """

      assert unscoped_selectors(css) == []
    end

    test "rejects a bare prefix and unscoped selectors, also inside @media" do
      css = """
      .lumenfoo {
        color: var(--color-ink);
      }

      .lumen a,
      body {
        color: var(--color-ink);
      }

      @media (max-width: 60rem) {
        a,
        .lumen p {
          color: var(--color-ink);
        }
      }
      """

      assert unscoped_selectors(css) == [".lumenfoo", "body", "a"]
    end
  end

  describe "the shared kit in app.css" do
    setup do
      css = File.read!("assets/css/app.css")

      kit =
        css
        |> css_rules()
        |> Enum.filter(fn {selectors, _body} -> Enum.any?(selectors, &(&1 =~ "lumen")) end)

      %{css: css, kit: kit}
    end

    test "every rule that names a lumen class is scoped under .lumen", %{kit: kit} do
      unscoped =
        for {selectors, _body} <- kit,
            selector <- selectors,
            not (selector =~ ~r/^\.lumen([\s\-_.:,>{]|$)/),
            do: selector

      assert kit != []
      assert unscoped == []
    end

    test "defines every shell and kit class", %{kit: kit} do
      selectors = Enum.flat_map(kit, fn {selectors, _body} -> selectors end)

      for class <- @shell_classes ++ @kit_classes do
        assert Enum.any?(selectors, &(&1 =~ ~r/\.#{Regex.escape(class)}(?![\w-])/)),
               "app.css has no rule for .#{class}"
      end
    end

    test "uses no raw colour values", %{kit: kit} do
      for {selectors, body} <- kit do
        refute body =~ ~r/#[0-9a-fA-F]{3,8}\b/, "#{inspect(selectors)} has a hex colour"

        for function <- ~w[rgb( rgba( hsl( hsla( oklch(] do
          refute body =~ function, "#{inspect(selectors)} uses #{function})"
        end
      end
    end

    test "every font-family comes from a token", %{kit: kit} do
      values =
        for {_selectors, body} <- kit,
            [value] <- Regex.scan(~r/font-family:\s*([^;}]+)/, body, capture: :all_but_first),
            do: value

      assert values != []

      for value <- values do
        assert String.starts_with?(String.trim(value), "var(--font-"),
               "font-family #{inspect(value)} is not a token"
      end
    end

    test "respects reduced motion", %{css: css} do
      assert css =~ ~r/@media \(prefers-reduced-motion: reduce\)\s*\{\s*\.lumen \*/
    end

    test "the body canvas takes the page background from the token", %{kit: kit} do
      assert {_, body} = Enum.find(kit, fn {selectors, _} -> selectors == [".lumen-body"] end)
      assert body =~ "background-color: var(--color-paper)"
    end

    test "the flash notice, its text and close button are restyled with tokens", %{kit: kit} do
      notice =
        Enum.filter(kit, fn {selectors, _} -> Enum.any?(selectors, &(&1 =~ "lumen-notice")) end)

      bodies = Enum.map_join(notice, "\n", fn {_, body} -> body end)

      for token <-
            ~w(--color-paper-2 --color-paper-3 --color-ink --color-ink-2 --color-ink-3 --color-control --color-danger) do
        assert bodies =~ "var(#{token})", "notice rules never use #{token}"
      end

      assert Enum.any?(notice, fn {selectors, _} ->
               Enum.any?(selectors, &(&1 =~ ".lumen-notice__close"))
             end)
    end

    test "the flash component carries no palette utilities of its own" do
      source = File.read!("lib/tr_web/components/core_components.ex")
      [_, flash] = String.split(source, "def flash(assigns) do", parts: 2)
      [flash | _] = String.split(flash, "def flash_group", parts: 2)

      assert flash =~ "lumen-notice"
      refute flash =~ ~r/\bring-/
      refute flash =~ ~r/(emerald|rose|zinc|terminal|text-black|text-white)/
    end

    test "every custom property used by the stylesheets is defined in tokens.css", %{css: css} do
      tokens = File.read!("assets/css/tokens.css")
      home = File.read!("assets/css/home.css")

      used =
        ~r/var\((--[\w-]+)/
        |> Regex.scan(css <> home <> File.read!("assets/css/highlight.css"),
          capture: :all_but_first
        )
        |> List.flatten()
        |> Enum.uniq()
        |> Enum.reject(&String.starts_with?(&1, "--tw-"))

      for property <- used do
        assert tokens =~ "#{property}:", "#{property} is used but tokens.css does not define it"
      end
    end
  end

  describe "case rulings" do
    setup do
      %{rules: "assets/css/app.css" |> File.read!() |> css_rules()}
    end

    test "page ledes keep the source capitalisation; page titles stay lowercase", %{rules: rules} do
      {_, lede} =
        Enum.find(rules, fn {selectors, _} -> selectors == [".lumen .lumen-page-lede"] end)

      refute lede =~ "text-transform"

      {_, title} =
        Enum.find(rules, fn {selectors, _} -> selectors == [".lumen .lumen-page-title"] end)

      assert title =~ "text-transform: lowercase"

      for {selectors, body} <- rules, Enum.any?(selectors, &(&1 =~ "lumen-page-lede")) do
        refute body =~ "text-transform: lowercase", "#{inspect(selectors)} lowercases a lede"
      end
    end

    test "the home page keeps its approved lowercase prose" do
      home = "assets/css/home.css" |> File.read!() |> css_rules()
      {_, lede} = Enum.find(home, fn {selectors, _} -> selectors == [".lumen .lumen-lede"] end)
      assert lede =~ "text-transform: lowercase"
    end

    test "the footer email is kept as typed by its own class, not by matching its href", %{
      rules: rules
    } do
      {_, email} =
        Enum.find(rules, fn {selectors, _} ->
          selectors == [".lumen .lumen-foot__line .lumen-foot__email"]
        end)

      assert email =~ "text-transform: none"
      refute File.read!("assets/css/app.css") =~ "href$="
    end
  end

  describe "the labs terminal on a phone" do
    setup do
      %{css: File.read!("assets/css/app.css")}
    end

    test "types at 16px so iOS does not zoom into it", %{css: css} do
      [_, phone] =
        String.split(css, "@media (max-width: 40rem) {\n  .lumen .tr-term-bar,", parts: 2)

      [phone | _] = String.split(phone, "\n}\n", parts: 2)

      assert phone =~ ~r/\.lumen \.tr-term \{\s*font-size: 1rem;/
      assert css =~ ~r/\.lumen \.tr-v86-screen \.xterm-helper-textarea \{\s*font-size: 1rem;/
    end

    test "lets the command line wrap under a long prompt instead of clipping it", %{css: css} do
      rules = css_rules(css)
      {_, row} = Enum.find(rules, fn {selectors, _} -> selectors == [".lumen .tr-term-cur"] end)
      assert row =~ "flex-wrap: wrap"

      {_, input} =
        Enum.find(rules, fn {selectors, _} -> ".lumen .tr-term-in" in selectors end)

      assert input =~ "min-width: 0"

      scripted = File.read!("assets/js/challenges/scripted.js")
      assert scripted =~ ~s|matchMedia("(max-width: 40rem)")|
      assert scripted =~ "type 'reset' to retry"
    end

    test "the real-Linux terminal lets go of the keyboard on a double Escape and takes it back by key" do
      js = File.read!("assets/js/challenges/v86.js")

      assert js =~ "attachCustomKeyEventHandler((e) => this.onTerminalKey(e))"
      assert js =~ "const DOUBLE_ESCAPE_MS = 600;"
      [_, handler] = String.split(js, "  onTerminalKey(e) {", parts: 2)
      [handler | _] = String.split(handler, "\n  }\n", parts: 2)
      # A lone Escape goes on to the guest; the second one within the window is kept from it.
      assert handler =~ ~s|e.key !== "Escape"|
      assert handler =~ "now - this.lastEscape <= DOUBLE_ESCAPE_MS"
      assert handler =~ "this.deactivate({ focusOverlay: true })"
      assert handler =~ "return false;"
      assert handler =~ "this.lastEscape = now;"
      assert js =~ ~s|this.overlay.setAttribute("role", "button")|
      assert js =~ ~s|this.overlay.setAttribute("tabindex", "0")|
      assert js =~ ~s|e.key === "Enter" \|\| e.key === " "|
      assert js =~ "escapeHtml(w.release)"

      css = File.read!("assets/css/app.css")

      assert css =~
               ~r/\.lumen \.tr-v86-overlay-ready:focus-visible \.tr-v86-ovtext \{\s*outline: 2px solid var\(--term-accent\)/
    end

    test "the code-block copy labels are translated through the page's strings" do
      assert TrWeb.Layouts.ui_strings("es").code == %{
               copy: "Copiar código",
               copied: "Código copiado",
               failed: "No se pudo copiar",
               html_copied: "¡Copiado!"
             }

      js = File.read!("assets/js/app.js")
      assert js =~ "words.copy"
      assert js =~ "button.innerText = copiedLabel"
      assert js =~ "button.innerText = failedLabel"
    end

    test "a long placeholder ends in an ellipsis rather than a cut word" do
      rules = "assets/css/app.css" |> File.read!() |> css_rules()
      {_, input} = Enum.find(rules, fn {selectors, _} -> selectors == [".lumen .lumen-input"] end)
      assert input =~ "text-overflow: ellipsis"
    end

    test "the escape hint is translated through the page's strings" do
      assert TrWeb.Layouts.ui_strings("en").terminal.release ==
               "Press Esc twice to leave the terminal"

      assert TrWeb.Layouts.ui_strings("es").terminal.release ==
               "Apretá Esc dos veces para salir de la terminal"
    end

    test "the certificate name is cleaned and capped before it is drawn" do
      js = File.read!("assets/js/labs-rewards.js")

      assert js =~ "const MAX_NAME = 40;"
      assert js =~ "export function certificateName(raw)"
      assert js =~ ~S|.replace(/[\u0000-\u001F\u007F-\u009F]/g, "")|
      assert js =~ "Array.from(cleaned).slice(0, MAX_NAME)"
      assert js =~ ~s|certificateName(window.prompt(|
    end
  end

  describe "the loading bar" do
    test "takes the accent token and casts no shadow" do
      js = File.read!("assets/js/app.js")

      assert js =~ ~s|tokenHex("--color-accent")|
      assert js =~ "shadowBlur: 0"
      refute js =~ ~r/#[0-9a-fA-F]{3,8}\b|rgba?\(/
    end
  end

  describe "the core table on a phone" do
    test "shows the same scroll-edge cue as article tables, on paper and on a card" do
      rules = "assets/css/app.css" |> File.read!() |> css_rules()

      for selector <- [".lumen .lumen-table-scroll", ".lumen .lumen-card .lumen-table-scroll"] do
        {_, body} = Enum.find(rules, fn {selectors, _} -> selectors == [selector] end)
        assert body =~ "overflow-x: auto" or selector =~ "card"
        assert body =~ "local"
        assert body =~ "var(--color-control)"
        refute body =~ "box-shadow"
      end
    end
  end

  describe "the base layer in app.css" do
    setup do
      %{base: "assets/css/app.css" |> File.read!() |> layer_block("base")}
    end

    test "takes its colours from tokens", %{base: base} do
      refute base =~ ~r/#[0-9a-fA-F]{3,8}\b/, "the base layer contains a hex colour"

      for function <- ~w[rgb( rgba( hsl( hsla( oklch(] do
        refute base =~ function, "the base layer uses #{function})"
      end

      for property <- ~w(--color-paper --color-ink --color-accent --color-rule --color-control) do
        assert base =~ "var(#{property})", "the base layer never uses #{property}"
      end
    end

    test "names no font face directly", %{base: base} do
      values =
        ~r/font-family:\s*([^;}]+)/
        |> Regex.scan(base, capture: :all_but_first)
        |> List.flatten()

      assert values != []

      for value <- values do
        assert String.starts_with?(String.trim(value), "var(--font-"),
               "font-family #{inspect(value)} is not a token"
      end
    end

    test "sets headings in the display face at weight 400, never italic", %{base: base} do
      assert [_, block] = Regex.run(~r/h1,\s*h2,\s*h3,\s*h4,\s*h5,\s*h6\s*\{([^}]*)\}/, base)
      assert block =~ "font-family: var(--font-display)"
      assert block =~ "font-weight: 400"
      assert block =~ "font-style: normal"
    end

    test "styles selection and scrollbars from tokens", %{base: base} do
      assert base =~ ~r/::selection\s*\{[^}]*var\(--color-accent\)/
      assert base =~ ~r/scrollbar-color:\s*var\(--color-[\w-]+\)\s+var\(--color-[\w-]+\)/
    end
  end

  describe "tailwind.config.js" do
    setup do
      %{config: File.read!("assets/tailwind.config.js")}
    end

    test "keeps no retired colour, glow shadow or unused variant", %{config: config} do
      for retired <- ["terminal:", "accent:", "danger:", "boxShadow", "glow", "darkMode"] do
        refute config =~ retired, "tailwind.config.js still has #{retired}"
      end

      for unused <- ["phx-click-loading", "phx-change-loading"] do
        refute config =~ ~s|addVariant("#{unused}"|
      end

      assert config =~ ~s|addVariant("phx-submit-loading"|
      assert config =~ ~s|addVariant("phx-no-feedback"|
    end

    test "maps every lumen colour to its token with opacity support", %{config: config} do
      for name <- @tailwind_colours do
        assert config =~
                 ~s|"lumen-#{name}": "color-mix(in oklch, var(--color-#{name}) calc(<alpha-value> * 100%), transparent)"|,
               "lumen-#{name} is not mapped to --color-#{name} with <alpha-value>"
      end
    end

    test "points the font families at the tokens", %{config: config} do
      assert config =~ ~s|display: ["var(--font-display)"]|
      assert config =~ ~s|sans: ["var(--font-body)"]|
      assert config =~ ~s|mono: ["var(--font-mono)"]|
    end
  end

  describe "the post page stylesheet" do
    setup do
      %{css: File.read!("assets/css/app.css")}
    end

    test "every lumen class the post page, the comments and the code bar emit has a rule", %{
      css: css
    } do
      sources =
        ~w(lib/tr_web/live/post_live.ex lib/tr_web/components/comment.ex assets/js/app.js)
        |> Enum.map_join("\n", &File.read!/1)

      emitted =
        ~r/\blumen-[a-z0-9_-]*[a-z0-9]/
        |> Regex.scan(sources)
        |> List.flatten()
        |> Enum.uniq()
        # lumen-rows only names the container; the TOC indent classes are built from a number and
        # are checked below.
        |> Enum.reject(&(&1 in ~w(lumen-rows lumen-toc__item--i)))

      assert "lumen-prose" in emitted

      for class <- emitted do
        assert css =~ ~r/\.#{Regex.escape(class)}(?![\w-])/, "app.css has no rule for .#{class}"
      end

      for indent <- 1..3 do
        assert css =~ ".lumen-toc__item--i#{indent} "
      end
    end

    test "no italic anywhere in the article body", %{css: css} do
      prose =
        css
        |> css_rules()
        |> Enum.filter(fn {selectors, _} -> Enum.any?(selectors, &(&1 =~ "lumen-prose")) end)

      refute Enum.any?(prose, fn {_, body} -> body =~ "font-style: italic" end)

      assert Enum.any?(prose, fn {selectors, body} ->
               Enum.any?(selectors, &(&1 =~ "em")) and body =~ "font-style: normal"
             end)
    end

    test "running text keeps a reading measure while code and tables keep the column", %{css: css} do
      rules = css_rules(css)

      {_, text} =
        Enum.find(rules, fn {selectors, _} -> ".lumen .lumen-prose > p" in selectors end)

      assert text =~ "max-width: 33em"

      {selectors, _} =
        Enum.find(rules, fn {selectors, _} -> ".lumen .lumen-prose > p" in selectors end)

      for tag <- ~w(ul ol blockquote), do: assert(".lumen .lumen-prose > #{tag}" in selectors)
      refute Enum.any?(selectors, &(&1 =~ ~r/pre|table|tr-|img|iframe/))

      {_, headings} =
        Enum.find(rules, fn {selectors, _} -> ".lumen .lumen-prose > h5" in selectors end)

      assert headings =~ "max-width: 37rem"
    end

    test "a wide table shows an edge cue, and an unwrapped one cannot widen the page", %{css: css} do
      rules = css_rules(css)

      {_, box} =
        Enum.find(rules, fn {selectors, _} -> selectors == [".lumen .lumen-prose .tr-table"] end)

      assert box =~ "overflow-x: auto"
      assert box =~ "local"
      assert box =~ "var(--color-control)"
      refute box =~ "box-shadow"

      {_, loose} =
        Enum.find(rules, fn {selectors, _} ->
          selectors == [
            ".lumen .lumen-prose > table",
            ".lumen .lumen-prose :not(.tr-table) > table"
          ]
        end)

      assert loose =~ "overflow-x: auto"
      assert loose =~ "max-width: 100%"
    end

    test "copy buttons and TOC links keep a 44px hit area", %{css: css} do
      for class <- ~w(lumen-code__copy lumen-toc__link lumen-react lumen-comment__action) do
        {_, body} =
          css
          |> css_rules()
          |> Enum.find(fn {selectors, _} -> selectors == [".lumen .#{class}"] end)

        assert body =~ "min-height: 2.75rem", ".#{class} is shorter than 44px"
      end
    end
  end

  describe "highlight.css" do
    setup do
      %{css: File.read!("assets/css/highlight.css")}
    end

    test "maps Highlight.js classes onto the code tokens only", %{css: css} do
      refute css =~ ~r/#[0-9a-fA-F]{3,8}\b/, "highlight.css contains a hex colour"

      for function <- ~w[rgb( rgba( hsl( hsla( oklch( color-mix(] do
        refute css =~ function, "highlight.css uses #{function})"
      end

      refute css =~ ".dark"
      refute css =~ "font-style: italic"

      used = ~r/var\((--[\w-]+)\)/ |> Regex.scan(css, capture: :all_but_first) |> List.flatten()
      assert Enum.sort(Enum.uniq(used)) == Enum.sort(@code_tokens)
    end

    test "app.css imports it and the old Gruvbox theme is gone" do
      assert File.read!("assets/css/app.css") =~ ~s(@import "./highlight.css";)
      refute File.exists?("assets/css/highlight-gruvbox.css")
    end
  end

  describe "code tokens" do
    test "each reads at 4.5:1 on paper, paper-2 and paper-3 in both palettes, inside sRGB" do
      tokens = File.read!("assets/css/tokens.css")
      [before_dark, night] = String.split(tokens, ".dark {", parts: 2)
      [_, day] = String.split(before_dark, ":root {", parts: 2)

      for {palette, block} <- [day: day, night: night],
          token <- @code_tokens,
          surface <- ~w(--color-paper --color-paper-2 --color-paper-3) do
        fg = oklch!(block, token)
        bg = oklch!(block, surface)

        assert in_srgb?(fg), "#{palette} #{token} is outside sRGB"
        ratio = contrast(fg, bg)

        assert ratio >= 4.5,
               "#{palette} #{token} on #{surface} is #{Float.round(ratio, 2)}:1, under 4.5:1"
      end
    end
  end

  # The labs' terminal viewport is an allowed exception to the two palettes: it stays a dark terminal
  # in Day and Night alike, with its own tokens.
  @term_surfaces ~w(--term-bg --term-bg-2)
  @term_text ~w(--term-fg --term-muted --term-accent --term-ok --term-err --term-warn
                --term-blue --term-magenta --term-cyan)
  @term_tokens @term_surfaces ++ ~w(--term-rule --term-control) ++ @term_text

  describe "terminal tokens" do
    setup do
      tokens = File.read!("assets/css/tokens.css")
      [before_dark, night] = String.split(tokens, ".dark {", parts: 2)
      [_, day] = String.split(before_dark, ":root {", parts: 2)
      %{day: day, night: night}
    end

    test "are defined once, so Day and Night share them", %{day: day, night: night} do
      for token <- @term_tokens do
        assert day =~ "#{token}:", "tokens.css does not define #{token}"

        refute night =~ "#{token}:",
               "#{token} is redefined for Night; the terminal must not change"
      end
    end

    test "every terminal foreground reads at 4.5:1 on both terminal surfaces, inside sRGB", %{
      day: day
    } do
      for token <- @term_text ++ @term_surfaces ++ ~w(--term-rule --term-control) do
        assert in_srgb?(oklch!(day, token)), "#{token} is outside sRGB"
      end

      for token <- @term_text, surface <- @term_surfaces do
        ratio = contrast(oklch!(day, token), oklch!(day, surface))
        assert ratio >= 4.5, "#{token} on #{surface} is #{Float.round(ratio, 2)}:1, under 4.5:1"
      end
    end

    test "the terminal control boundary reaches 3:1 on both surfaces", %{day: day} do
      for surface <- @term_surfaces do
        ratio = contrast(oklch!(day, "--term-control"), oklch!(day, surface))
        assert ratio >= 3.0, "--term-control on #{surface} is #{Float.round(ratio, 2)}:1"
      end
    end
  end

  @lab_sources ~w(assets/js/challenges/index.js assets/js/challenges/scripted.js
                  assets/js/challenges/v86.js assets/js/challenges/activity.js
                  assets/js/challenges/tokens.js assets/js/mystery.js assets/js/labs-rewards.js)

  # Classes the runners build from a variable, so a scan of the source cannot see them whole.
  @lab_built_classes ~w(tr-term-cmd tr-term-ok tr-term-err tr-term-hint tr-term-muted
                        tr-v86-status-ok tr-v86-status-err tr-v86-status-hint tr-v86-status-muted
                        tr-mystery-solved tr-mystery-deadend
                        lumen-heatmap__cell--1 lumen-heatmap__cell--2 lumen-heatmap__cell--3
                        lumen-lab--done lumen-track--complete)

  describe "the labs stylesheet" do
    setup do
      %{css: File.read!("assets/css/app.css")}
    end

    test "every class the labs page and the challenge runners emit has a rule under .lumen", %{
      css: css
    } do
      template = File.read!("lib/tr_web/live/labs_live.ex")

      from_template =
        ~r/class="([^"]+)"/
        |> Regex.scan(template, capture: :all_but_first)
        |> Enum.flat_map(fn [classes] -> String.split(classes) end)

      # Ids, storage keys and the asset repository share the tr- prefix but are not classes.
      not_classes = ~w(tr-xterm-css tr-lab-assets tr-ui-strings)

      [_, hook] =
        "assets/js/app.js" |> File.read!() |> String.split("Hooks.LabProgress = {", parts: 2)

      [hook | _] = String.split(hook, "\nHooks.", parts: 2)

      from_js =
        ~r/\b(?:tr|lumen)-[a-z0-9_-]*[a-z0-9](?![\w$-])/
        |> Regex.scan(Enum.map_join(@lab_sources, "\n", &File.read!/1) <> hook)
        |> List.flatten()
        |> Enum.reject(&(&1 in not_classes))

      emitted = Enum.uniq(from_template ++ from_js ++ @lab_built_classes)

      assert "tr-challenge" in emitted
      assert "lumen-track" in emitted

      for class <- emitted do
        assert css =~ ~r/\n\s*\.lumen [^{}]*\.#{Regex.escape(class)}(?![\w-])/,
               "app.css has no .lumen-scoped rule for .#{class}"
      end
    end

    test "no widget rule depends on the palette class; the terminal is the same in both", %{
      css: css
    } do
      refute css =~ ~r/\.dark[^{}]*\.(tr-|lumen-lab|lumen-track|lumen-streak|lumen-heatmap)/

      refute css =~
               ~r/(^|\n)\s*\.tr-(term|v86|challenge|scripted|solved|mystery|hm|streak|track|reward|lab)[^{}]*\{/
    end

    test "the terminal viewport takes the terminal tokens and the input ring the focus token", %{
      css: css
    } do
      rules = css_rules(css)

      {_, viewport} =
        Enum.find(rules, fn {selectors, _} -> ".lumen .tr-v86-screen" in selectors end)

      assert viewport =~ "var(--term-bg)"
      assert viewport =~ "var(--term-fg)"

      {selectors, ring} =
        Enum.find(rules, fn {selectors, _} -> ".lumen .tr-term:focus-within" in selectors end)

      assert ".lumen .tr-v86-active .tr-v86-screen" in selectors
      assert ring =~ "outline: 2px solid var(--color-focus)"
    end

    test "nothing in the labs rules is italic or animated on anything but transform", %{css: css} do
      labs =
        css
        |> css_rules()
        |> Enum.filter(fn {selectors, _} ->
          Enum.any?(
            selectors,
            &(&1 =~
                ~r/\.(tr-(term|v86|challenge|scripted|solved|mystery)|lumen-lab|lumen-track|lumen-streak|lumen-heatmap|lumen-meter)/)
          )
        end)

      assert labs != []

      for {selectors, body} <- labs do
        refute body =~ "font-style: italic", "#{inspect(selectors)} is italic"
        refute body =~ ~r/box-shadow:(?!\s*none)/, "#{inspect(selectors)} draws a shadow"
        refute body =~ ~r/transition:\s*(width|all|background|border)/, inspect(selectors)
      end
    end

    test "controls on the labs page and in the widgets keep a 44px hit area", %{css: css} do
      rules = css_rules(css)

      for selector <-
            ~w(.tr-v86-start .tr-mystery-choice .tr-mystery-back .lumen-lab) ++
              [".lumen-labs__index a", ".lumen-labs__posts a"] do
        {_, body} = Enum.find(rules, fn {selectors, _} -> selectors == [".lumen #{selector}"] end)
        assert body =~ "min-height: 2.75rem", "#{selector} is shorter than 44px"
      end
    end

    test "the runners and the labs hook carry no colour literal or font face" do
      app = File.read!("assets/js/app.js")
      [_, hook] = String.split(app, "Hooks.LabProgress = {", parts: 2)
      [hook | _] = String.split(hook, "\nHooks.", parts: 2)

      for {name, source} <- [
            {"LabProgress", hook} | Enum.map(@lab_sources, &{&1, File.read!(&1)})
          ] do
        refute source =~ ~r/#[0-9a-fA-F]{3,8}\b/, "#{name} has a hex colour"
        refute source =~ ~r/\b(rgba?|hsla?|oklch)\(/, "#{name} has a colour function"
        refute source =~ ~r/JetBrains|Verdana|Menlo|Consolas/, "#{name} names a font face"
      end
    end
  end

  defp oklch!(block, token) do
    [_, l, c, h] =
      Regex.run(~r/#{Regex.escape(token)}:\s*oklch\(([\d.]+)%\s+([\d.]+)\s+([\d.]+)\)/, block)

    {String.to_float(ensure_float(l)) / 100, String.to_float(ensure_float(c)),
     String.to_float(ensure_float(h))}
  end

  defp ensure_float(value), do: if(String.contains?(value, "."), do: value, else: value <> ".0")

  defp linear_srgb({l, c, h}) do
    rad = h * :math.pi() / 180
    a = c * :math.cos(rad)
    b = c * :math.sin(rad)

    l_ = :math.pow(l + 0.3963377774 * a + 0.2158037573 * b, 3)
    m_ = :math.pow(l - 0.1055613458 * a - 0.0638541728 * b, 3)
    s_ = :math.pow(l - 0.0894841775 * a - 1.2914855480 * b, 3)

    [
      4.0767416621 * l_ - 3.3077115913 * m_ + 0.2309699292 * s_,
      -1.2684380046 * l_ + 2.6097574011 * m_ - 0.3413193965 * s_,
      -0.0041960863 * l_ - 0.7034186147 * m_ + 1.7076147010 * s_
    ]
  end

  defp in_srgb?(colour), do: Enum.all?(linear_srgb(colour), &(&1 >= -0.0005 and &1 <= 1.0005))

  defp luminance(colour) do
    [r, g, b] = colour |> linear_srgb() |> Enum.map(&min(1.0, max(0.0, &1)))
    0.2126 * r + 0.7152 * g + 0.0722 * b
  end

  defp contrast(fg, bg) do
    {x, y} = {luminance(fg), luminance(bg)}
    (max(x, y) + 0.05) / (min(x, y) + 0.05)
  end

  defp css_rules(css) do
    css
    |> String.replace(~r/\/\*.*?\*\//s, "")
    |> then(&Regex.scan(~r/([^{}]+)\{([^{}]*)\}/, &1, capture: :all_but_first))
    |> Enum.map(fn [selector_text, body] ->
      selectors =
        selector_text
        |> String.split(",")
        |> Enum.map(&(&1 |> String.replace(~r/\s+/, " ") |> String.trim()))
        |> Enum.reject(&(&1 == ""))

      {selectors, body}
    end)
  end

  defp layer_block(css, name) do
    [_, rest] = String.split(css, "@layer #{name} {", parts: 2)
    take_block(rest, 1, [])
  end

  defp take_block(_rest, 0, acc), do: acc |> Enum.reverse() |> IO.iodata_to_binary()
  defp take_block("{" <> rest, depth, acc), do: take_block(rest, depth + 1, ["{" | acc])

  defp take_block("}" <> rest, depth, acc) do
    if depth == 1, do: take_block(rest, 0, acc), else: take_block(rest, depth - 1, ["}" | acc])
  end

  defp take_block(<<char::utf8, rest::binary>>, depth, acc),
    do: take_block(rest, depth, [<<char::utf8>> | acc])

  defp unscoped_selectors(css) do
    {selectors, _stack, _pending} =
      css
      |> String.split("\n")
      |> Enum.map(&String.trim/1)
      |> Enum.reduce({[], [], []}, &classify_line/2)

    selectors
    |> Enum.reverse()
    |> Enum.reject(&(&1 =~ ~r/^\.lumen([\s\-_.:,>{]|$)/))
  end

  defp classify_line("", acc), do: acc

  defp classify_line("}" <> _, {found, [_ | stack], pending}), do: {found, stack, pending}

  defp classify_line(line, {found, [:rule | _] = stack, pending}) do
    if String.ends_with?(line, "{"),
      do: {found, [:rule | stack], pending},
      else: {found, stack, pending}
  end

  defp classify_line("@" <> _ = line, {found, stack, pending}) do
    if String.ends_with?(line, "{"),
      do: {found, [:at | stack], pending},
      else: {found, stack, pending}
  end

  defp classify_line(line, {found, stack, pending}) do
    if String.ends_with?(line, "{") do
      selector_text = Enum.join(Enum.reverse([String.trim_trailing(line, "{") | pending]), " ")

      parts =
        selector_text
        |> String.split(",")
        |> Enum.map(&String.trim/1)
        |> Enum.reject(&(&1 == ""))

      {Enum.reverse(parts) ++ found, [:rule | stack], []}
    else
      {found, stack, [line | pending]}
    end
  end

  test "every font url in tokens.css is served", %{conn: conn} do
    paths =
      ~r/url\("(\/fonts\/[^"]+)"\)/
      |> Regex.scan(File.read!("assets/css/tokens.css"), capture: :all_but_first)
      |> List.flatten()

    assert length(paths) == 6

    for path <- paths do
      assert get(conn, path).status == 200, "#{path} is not served"
    end
  end
end
