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
    --space-2xs --space-xs --space-sm --space-md --space-lg --space-xl
    --space-2xl --space-3xl --space-4xl
    --text-xs --text-sm --text-base --text-lg --text-xl --text-display
    --gutter --measure --rule-hair --ease-out --dur-fast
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
    for file <- ~w(app.css tokens.css home.css),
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

    test "respects reduced motion", %{css: css} do
      assert css =~ "prefers-reduced-motion"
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

    test "the body canvas takes the page background from the token", %{css: css} do
      assert [_, block] = Regex.run(~r/\n\.lumen-body\.lumen-body\s*\{([^}]*)\}/, css)
      assert block =~ "background-color: var(--color-paper)"
    end

    test "the flash box, text and close button are restyled with tokens", %{css: css} do
      flash_rules =
        ~r/\n\.lumen \.lumen-flash[^{]*\{[^}]*\}/
        |> Regex.scan(css)
        |> List.flatten()
        |> Enum.join("\n")

      for token <-
            ~w(--color-paper-2 --color-paper-3 --color-ink --color-ink-2 --color-ink-3 --color-control) do
        assert flash_rules =~ "var(#{token})", "flash rules never use #{token}"
      end

      assert flash_rules =~ ~r/\.lumen-flash[^{]*button[^{]*\{/
      assert flash_rules =~ ~r/box-shadow:\s*none/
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
