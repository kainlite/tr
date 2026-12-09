defmodule TrWeb.LumenPagesTest do
  @moduledoc """
  Contact, About, Privacy, the account pages, settings, the dashboard, the
  error pages, the search palette and the cookie banner in the Lumen look.
  """
  use TrWeb.ConnCase, async: false

  import Phoenix.LiveViewTest
  import Tr.AccountsFixtures

  # Classes and decorations the old terminal look used; none may survive on these pages.
  @old ~w(terminal- zinc- accent-light accent-dim accent-muted text-accent bg-accent
          text-danger yellow- text-white bg-white logo-full logo-prompt tag-pill)

  @signed_out_pages ~w(/en/contact /es/contact /en/about /es/about /en/privacy /en/users/log_in
                       /es/users/log_in /en/users/register /en/users/reset_password /users/confirm)

  defp document(conn, path),
    do: conn |> get(path) |> html_response(200) |> Floki.parse_document!()

  defp main(document) do
    assert [main] = Floki.find(document, "main.lumen-main")
    main
  end

  defp main_of(html), do: html |> Floki.parse_document!() |> main()

  defp refute_old_look(node) do
    html = Floki.raw_html(node)

    for old <- @old do
      refute html =~ old, "found the old class #{old}"
    end

    # Decorative shell prompts such as `$ mail -s "hello" segfault` are gone.
    refute Floki.text(node) =~ ~r/^\s*\$ /m
  end

  describe "the signed-out pages" do
    for path <- @signed_out_pages do
      test "#{path} renders under the shell with a serif page title and no old classes", %{
        conn: conn
      } do
        document = document(conn, unquote(path))

        assert [_] = Floki.find(document, "header.lumen-nav")
        assert [_] = Floki.find(document, "footer.lumen-foot")
        main = main(document)
        assert [_] = Floki.find(main, "h1.lumen-page-title")
        refute_old_look(main)
      end
    end
  end

  describe "contact" do
    test "the form sits in a kit card next to the page head", %{conn: conn} do
      main = conn |> document(~p"/en/contact") |> main()

      assert [_] = Floki.find(main, ".lumen-split > header.lumen-page-head")
      assert [form] = Floki.find(main, ".lumen-split > .lumen-card form#contact_form.lumen-form")

      for name <- ~w(contact[name] contact[email]) do
        assert [_] = Floki.find(form, ".lumen-field input.lumen-input[name='#{name}']")
      end

      assert [_] = Floki.find(form, ".lumen-field textarea.lumen-input[name='contact[message]']")
      assert [_] = Floki.find(form, "button.lumen-btn")
    end

    test "the other places to find the author are plain links in the head", %{conn: conn} do
      main = conn |> document(~p"/en/contact") |> main()
      [hint] = Floki.find(main, ".lumen-page-head p.lumen-hint")

      assert Floki.text(hint) =~ ~r/You can also find me on\s+GitHub,\s+LinkedIn\s+and Twitter\./

      assert Floki.attribute(Floki.find(hint, "a"), "href") == [
               "https://github.com/kainlite",
               "https://www.linkedin.com/in/gabrielgarrido/",
               "https://twitter.com/kainlite"
             ]
    end

    test "validation errors mark the field and say what is wrong", %{conn: conn} do
      {:ok, lv, _html} = live(conn, ~p"/en/contact")

      html =
        lv
        |> form("#contact_form", contact: %{"name" => "", "email" => "nope", "message" => ""})
        |> render_change()

      document = Floki.parse_fragment!(html)

      assert [email] = Floki.find(document, "input[name='contact[email]']")
      assert Floki.attribute(email, "aria-invalid") == ["true"]

      assert "lumen-input--invalid" in (email
                                        |> Floki.attribute("class")
                                        |> hd()
                                        |> String.split())

      assert Floki.find(document, ".lumen-error")
             |> Enum.any?(&(Floki.text(&1) =~ "must have the @ sign and no spaces"))
    end
  end

  describe "account pages" do
    test "log in is one narrow column with quiet provider buttons, the divider and the form", %{
      conn: conn
    } do
      main = conn |> document(~p"/en/users/log_in") |> main()

      assert [column] = Floki.find(main, ".lumen-page.lumen-narrow")
      assert [_] = Floki.find(column, ".lumen-oauth")
      assert [divider] = Floki.find(column, ".lumen-oauth p.lumen-divider")
      assert String.trim(Floki.text(divider)) == "or"
      assert [_] = Floki.find(column, "form#login_form.lumen-form")
      assert [_] = Floki.find(column, "a.lumen-link[href='/users/reset_password']")
      assert [_] = Floki.find(column, ".lumen-page-lede a[href='/users/register']")
    end

    test "the provider buttons are quiet kit buttons with single-ink marks", %{conn: conn} do
      main = conn |> document(~p"/en/users/register") |> main()

      for href <- ~w(/auth/google /auth/github) do
        assert [button] = Floki.find(main, ".lumen-oauth a[href='#{href}']")
        classes = button |> Floki.attribute("class") |> hd() |> String.split()
        assert ~w(lumen-btn lumen-btn--quiet lumen-btn--block) -- classes == []

        assert [svg] = Floki.find(button, "svg.lumen-btn__icon")
        assert Floki.attribute(svg, "aria-hidden") == ["true"]
        assert Floki.attribute(svg, "fill") == ["currentColor"]
        refute Floki.raw_html(svg) =~ ~r/fill="#/
      end
    end

    test "the source has no colour literal in the provider marks" do
      refute File.read!("lib/tr_web/components/oauth.ex") =~ ~r/#[0-9a-fA-F]{3,8}\b/
    end

    test "the Spanish log in page is translated, including the provider buttons", %{conn: conn} do
      text = conn |> document(~p"/es/users/log_in") |> main() |> Floki.text()

      assert text =~ "Iniciá sesión en tu cuenta"
      assert text =~ "Continuar con Google"
      assert text =~ "Continuar con GitHub"
      assert text =~ "¿Olvidaste tu contraseña?"
    end

    test "the forms below the head link back to register and log in", %{conn: conn} do
      main = conn |> document(~p"/en/users/reset_password") |> main()

      assert [note] = Floki.find(main, "p.lumen-note")

      assert Floki.attribute(Floki.find(note, "a"), "href") == [
               "/users/register",
               "/users/log_in"
             ]

      refute Floki.text(note) =~ "|"
    end

    test "the confirmation form keeps its token as a plain hidden input", %{conn: conn} do
      main = conn |> document("/users/confirm/some-token") |> main()

      assert [input] = Floki.find(main, "form#confirmation_form input[type=hidden]")
      assert Floki.attribute(input, "name") == ["user[token]"]
      assert Floki.attribute(input, "value") == ["some-token"]
      assert Floki.find(main, "form#confirmation_form .lumen-field") == []
      refute_old_look(main)
    end

    test "settings are one narrow column of forms divided into sections", %{conn: conn} do
      conn = log_in_user(conn, user_fixture())
      main = conn |> document(~p"/en/users/settings") |> main()

      assert [column] = Floki.find(main, ".lumen-page.lumen-narrow")
      assert [_] = Floki.find(column, "h1.lumen-page-title")

      ids =
        column
        |> Floki.find(".lumen-sections > section > form.lumen-form")
        |> Enum.flat_map(&Floki.attribute(&1, "id"))

      assert ids == ~w(display_name_form email_form password_form accept_emails_form)
      assert [hidden] = Floki.find(column, "#password_form input#hidden_user_email")
      assert Floki.attribute(hidden, "type") == ["hidden"]
      assert Floki.attribute(hidden, "name") == ["user[email]"]
      refute_old_look(main)
    end

    test "the reset form shows its errors", %{conn: conn} do
      user = user_fixture()

      token =
        extract_user_token(fn url ->
          Tr.Accounts.deliver_user_reset_password_instructions(user, url)
        end)

      {:ok, lv, _html} = live(conn, ~p"/users/reset_password/#{token}")

      html =
        lv
        |> element("#reset_password_form")
        |> render_change(user: %{"password" => "short", "password_confirmation" => "other"})

      document = Floki.parse_fragment!(html)
      assert [_] = Floki.find(document, "h1.lumen-page-title")
      assert Floki.find(document, "#reset_password_form .lumen-error") != []
      assert Floki.find(document, "#reset_password_form [aria-invalid=true]") != []
    end
  end

  describe "about and privacy" do
    for path <- ~w(/en/about /en/privacy) do
      test "#{path} sets its text in lumen-prose inside the reading column", %{conn: conn} do
        main = conn |> document(unquote(path)) |> main()

        assert [_] = Floki.find(main, ".lumen-page.lumen-reading > header.lumen-page-head")

        assert Floki.find(main, ".lumen-reading > .lumen-prose, .lumen-reading .lumen-prose") !=
                 []
      end
    end

    test "the about page shows the Segfault logo whole, at its declared size", %{conn: conn} do
      for path <- ~w(/en/about /es/about) do
        html = conn |> get(path) |> html_response(200)
        [head] = html |> Floki.parse_document!() |> main() |> Floki.find("header.lumen-page-head")

        assert [logo] = Floki.find(head, "img.lumen-logo")
        assert Floki.attribute(logo, "src") |> hd() =~ ~r{^/images/segfault-logo\.png}
        assert Floki.attribute(logo, "alt") == ["Segfault logo"]
        assert Floki.attribute(logo, "width") == ["460"]
        assert Floki.attribute(logo, "height") == ["460"]
        refute html =~ "segfault.webp"
      end

      png = File.read!("priv/static/images/segfault-logo.png")
      assert <<0x89, "PNG", _::binary-size(12), width::32, height::32, _::binary>> = png
      assert {width, height} == {460, 460}

      # Shown whole (not cropped), with only a hairline control edge on the tile's own corners
      # (57.5px of 460 is 12.5%), so the dark tile still reads as a tile on the Night paper.
      css = File.read!("assets/css/app.css")
      [_, rule] = Regex.run(~r/\.lumen \.lumen-logo \{([^}]*)\}/, css)
      assert rule =~ "border: var(--rule-hair) solid var(--color-control);"
      assert rule =~ "border-radius: 12.5%;"
      refute rule =~ "object-fit"
      refute rule =~ "shadow"
      refute rule =~ "padding"
      refute css =~ "lumen-avatar"
    end

    test "pages without their own share image default to the Lumen share card", %{conn: conn} do
      for path <- ~w(/en/blog /en/about /en/no-such/page) do
        body = conn |> get(path) |> Map.fetch!(:resp_body)
        [image] = body |> Floki.parse_document!() |> Floki.find("meta[property='og:image']")

        assert image
               |> Floki.attribute("content")
               |> hd()
               |> String.ends_with?("/images/og-home.png")
      end
    end

    test "the about page has no Support section or donation links", %{conn: conn} do
      for path <- ~w(/en/about /es/about) do
        html = conn |> get(path) |> html_response(200)
        main = html |> Floki.parse_document!() |> main()

        headings = main |> Floki.find("h2") |> Enum.map(&String.trim(Floki.text(&1)))
        assert headings == ["About the blog", "Tech stack", "Contact"]

        refute html =~ "buymeacoffee"
        refute html =~ "Buy Me a Coffee"
        refute html =~ "sponsors"
        refute html =~ "Sponsors"
        assert Floki.find(main, "a.lumen-btn") == []
      end

      refute File.read!("lib/tr_web/controllers/page_html/about.html.heex") =~
               ~r/#[0-9a-fA-F]{3,8}\b/
    end

    test "the privacy policy keeps its text, now in paragraphs", %{conn: conn} do
      main = conn |> document(~p"/en/privacy") |> main()
      text = Floki.text(main)

      assert text =~ "Last updated: April 14, 2024"
      assert text =~ "_tr_key: Cookie to maintain your session."

      assert text =~
               "make sure to update your bookmarks and distrust any contact from the old domains."

      paragraphs = Floki.find(main, ".lumen-prose > p")
      assert length(paragraphs) > 20
      refute Enum.any?(paragraphs, &(String.trim(Floki.text(&1)) == ""))
    end
  end

  describe "error pages" do
    test "an unknown path renders the 404 page under the shell with the address and a way home",
         %{conn: conn} do
      conn = get(conn, "/en/no-such-page")
      assert conn.status == 404

      document = Floki.parse_document!(conn.resp_body)
      [body] = Floki.find(document, "body")
      assert body |> Floki.attribute("class") |> hd() =~ "lumen-body"

      assert [_] = Floki.find(document, "header.lumen-nav nav.lumen-nav__pill")
      assert [_] = Floki.find(document, "footer.lumen-foot")
      assert [_] = Floki.find(document, "script#tr-post-index")
      main = main(document)

      assert [address] = Floki.find(main, ".lumen-eyebrow .lumen-addr")
      assert Floki.text(address) == "0x0000DEAD"
      assert [_] = Floki.find(main, "h1.lumen-page-title")
      assert [_] = Floki.find(main, ".lumen-actions a.lumen-btn[href='/en']")
      assert Floki.find(main, ".lumen-tags a.lumen-tag") != []
      assert Floki.find(main, ".lumen-rows article.lumen-row") != []
      refute_old_look(main)
      refute conn.resp_body =~ "columns-3"
    end

    test "an unknown Spanish path gets the 404 page in Spanish", %{conn: conn} do
      conn = get(conn, "/es/no-such-page")
      assert conn.status == 404

      document = Floki.parse_document!(conn.resp_body)
      assert [html] = Floki.find(document, "html")
      assert Floki.attribute(html, "lang") == ["es"]

      main = main(document)
      assert [home] = Floki.find(main, ".lumen-actions a.lumen-btn[href='/es']")
      assert String.trim(Floki.text(home)) == "Inicio"
      assert Floki.text(main) =~ "Parece que no podemos encontrar la página que buscás"
      assert [_] = Floki.find(document, "nav.lumen-nav__pill a[hreflang=en][href='/en']")
    end

    test "the recent posts are in the page's language", %{conn: conn} do
      for locale <- ["en", "es"] do
        main = conn |> get("/#{locale}/no-such-page") |> Map.fetch!(:resp_body) |> main_of()

        titles = main |> Floki.find(".lumen-rows .lumen-row__title a") |> Enum.map(&Floki.text/1)
        hrefs = main |> Floki.find(".lumen-rows .lumen-row__title a") |> Floki.attribute("href")

        expected = Tr.Blog.recent_posts(locale, 7)

        assert Enum.map(titles, &String.trim/1) == Enum.map(expected, & &1.title)
        assert Enum.all?(hrefs, &String.starts_with?(&1, "/#{locale}/blog/"))
      end
    end

    test "odd request paths get the 404 page and are never echoed unescaped", %{conn: conn} do
      long = "/en/" <> String.duplicate("a", 4000)

      for path <- [
            "/en/%3Cscript%3Ealert(1)%3C/script%3E",
            "/es/blog/%3Cscript%3Ealert(1)%3C%2Fscript%3E/x",
            "/%22%3E%3Cscript%3Ealert(1)%3C/script%3E",
            long,
            "/no-such/page"
          ] do
        conn = get(conn, path)

        assert conn.status == 404, "#{String.slice(path, 0, 60)} gave #{conn.status}"
        refute conn.resp_body =~ "<script>alert(1)"
        refute conn.resp_body =~ ~s("><script>)

        assert [_] =
                 conn.resp_body |> Floki.parse_document!() |> Floki.find("h1.lumen-page-title")
      end
    end

    test "rendering an error page leaves the process locale as it was", %{conn: conn} do
      Gettext.put_locale(TrWeb.Gettext, "en")
      conn = get(conn, "/es/no-such-page")
      assert conn.status == 404
      assert conn.resp_body =~ "Inicio"
      assert Gettext.get_locale(TrWeb.Gettext) == "en"

      Gettext.put_locale(TrWeb.Gettext, "es")

      _ =
        TrWeb.ErrorHTML
        |> Phoenix.Template.render_to_string("404", "html", %{
          conn: %Plug.Conn{request_path: "/en/x"}
        })

      assert Gettext.get_locale(TrWeb.Gettext) == "es"
    after
      Gettext.put_locale(TrWeb.Gettext, "en")
    end

    test "the 500 page is translated", %{conn: conn} do
      _ = conn

      inner =
        Phoenix.Template.render_to_string(TrWeb.ErrorHTML, "500", "html", %{
          conn: %Plug.Conn{request_path: "/es/blog"}
        })

      text = inner |> Floki.parse_fragment!() |> Floki.text()
      refute text =~ "Something went wrong"
      refute text =~ "Go to Blog"
      assert text =~ "Inicio"
    end

    test "with no session behind it the footer offers no log in link", %{conn: conn} do
      body = conn |> get("/en/no-such-page") |> Map.fetch!(:resp_body)
      [footer] = body |> Floki.parse_document!() |> Floki.find("footer.lumen-foot")

      refute Floki.raw_html(footer) =~ "/users/log_in"
    end

    test "the 500 page renders in the error layout without any request assigns" do
      inner = Phoenix.Template.render_to_string(TrWeb.ErrorHTML, "500", "html", %{})

      html =
        %{inner_content: {:safe, inner}}
        |> TrWeb.ErrorHTML.root()
        |> Phoenix.HTML.Safe.to_iodata()
        |> IO.iodata_to_binary()

      document = Floki.parse_document!(html)
      main = main(document)

      assert [_] = Floki.find(document, "header.lumen-nav")
      assert Floki.text(main) =~ "Something went wrong"
      assert [_] = Floki.find(main, ".lumen-addr")
      assert [_] = Floki.find(main, "a.lumen-btn[href='/en']")
      refute_old_look(main)
    end
  end

  describe "the search palette" do
    test "the nav's search button carries the shortcut hint the palette fills in", %{conn: conn} do
      [nav] = conn |> document(~p"/en/blog") |> Floki.find("nav.lumen-nav__pill")

      assert [button] = Floki.find(nav, "button[data-open-palette]")
      assert [kbd] = Floki.find(button, "kbd[data-palette-kbd]")
      # LiveView must not wipe the text palette.js puts in it.
      assert Floki.attribute(kbd, "phx-update") == ["ignore"]
      assert Floki.attribute(kbd, "aria-hidden") == ["true"]
      assert Floki.text(kbd) == ""
    end

    test "the nav's search button says whether the palette is open", %{conn: conn} do
      [button] =
        conn
        |> document(~p"/en/blog")
        |> Floki.find("nav.lumen-nav__pill button[data-open-palette]")

      assert Floki.attribute(button, "aria-haspopup") == ["dialog"]
      assert Floki.attribute(button, "aria-expanded") == ["false"]

      # LiveView must not write the server's "false" back over an open palette.
      assert [mounted] = Floki.attribute(button, "phx-mounted")
      assert mounted =~ "ignore_attrs"
      assert mounted =~ "aria-expanded"

      js = File.read!("assets/js/palette.js")
      assert js =~ ~s|setAttribute("aria-expanded", value ? "true" : "false")|
      assert js =~ "setExpanded(open);"
    end

    test "palette.js closes on Escape from anywhere, keeps Tab inside and keeps focus on click" do
      js = File.read!("assets/js/palette.js")

      # A document-level handler while open, removed again on close.
      assert js =~ ~s|document.addEventListener("keydown", onDocumentKey, true)|
      assert js =~ ~s|document.removeEventListener("keydown", onDocumentKey, true)|
      assert js =~ ~s|e.key === "Escape"|
      assert js =~ ~s|e.key === "Tab"|
      # A press on the panel that is not on a control does not move focus to the page.
      assert js =~ ~s|box.addEventListener("mousedown"|
    end

    test "the palette's words come from the page, translated", %{conn: conn} do
      for {path, placeholder, empty} <- [
            {"/en/blog", "Jump to a page, lab, or post…", "No results"},
            {"/es/blog", "Saltá a una página, un lab o un artículo…", "Sin resultados"}
          ] do
        [script] = conn |> document(path) |> Floki.find("script#tr-ui-strings")
        strings = script |> Floki.text(js: true) |> Jason.decode!()

        assert strings["palette"]["placeholder"] == placeholder
        assert strings["palette"]["empty"] == empty
      end

      js = File.read!("assets/js/palette.js")
      assert js =~ "tr-ui-strings"
      assert js =~ "t.placeholder"
      assert js =~ "t.empty"
    end

    test "palette.js keeps its hooks and builds an accessible listbox" do
      js = File.read!("assets/js/palette.js")

      for hook <- ~w(tr-post-index tr-labs-index data-open-palette data-palette-kbd) do
        assert js =~ hook, "palette.js no longer reads #{hook}"
      end

      for aria <- ~w(role="listbox" role="option" aria-activedescendant aria-selected aria-modal) do
        assert js =~ aria, "palette.js does not set #{aria}"
      end

      assert js =~ "<kbd>esc</kbd>"
      assert js =~ "phx:page-loading-stop"
      refute js =~ ~r/#[0-9a-fA-F]{3,8}\b|rgba?\(/
    end
  end

  describe "stylesheets for these pages" do
    test "every lumen class these pages emit has a rule in app.css" do
      css = File.read!("assets/css/app.css")

      sources =
        (~w(lib/tr_web/live/contact_live.ex lib/tr_web/live/dashboard_live.ex
            lib/tr_web/components/oauth.ex lib/tr_web/controllers/page_html/about.html.heex
            lib/tr_web/controllers/page_html/privacy.html.heex) ++
           Path.wildcard("lib/tr_web/live/user_*_live.ex") ++
           Path.wildcard("lib/tr_web/controllers/error_html/*.heex"))
        |> Enum.map_join("\n", &File.read!/1)

      emitted =
        ~r/\blumen-[a-z0-9_-]*[a-z0-9]/
        |> Regex.scan(sources)
        |> List.flatten()
        |> Enum.uniq()
        # lumen-rows only names the container; its rows carry the rules.
        |> Enum.reject(&(&1 == "lumen-rows"))

      assert "lumen-narrow" in emitted

      for class <- emitted do
        assert css =~ ~r/\.#{Regex.escape(class)}(?![\w-])/, "app.css has no rule for .#{class}"
      end
    end

    test "the palette rules take every colour and face from the tokens" do
      css = File.read!("assets/css/app.css")
      # The palette section runs from its banner to the next section banner, or to the end.
      [_, rest] = String.split(css, "Cmd/Ctrl-K search palette.", parts: 2)
      [palette | _] = String.split(rest, "\n/* ----", parts: 2)
      assert palette =~ ".tr-palette-backdrop"

      assert palette =~ ".tr-palette-item.tr-palette-active"

      # The input's focus shows as a 2px ring in the focus colour on its row.
      assert palette =~
               ~r/\.tr-palette-field:has\(\.tr-palette-input:focus\)\s*\{[^}]*outline: 2px solid var\(--color-focus\)/

      assert palette =~ "var(--color-paper-2)"
      assert palette =~ "var(--color-control)"
      assert palette =~ "font-family: var(--font-mono)"
      refute palette =~ ~r/#[0-9a-fA-F]{3,8}\b/
      refute palette =~ ~r/\b(rgb|rgba|hsl|oklch)\(/
      refute palette =~ ~r/!important\s*[;}]/
      refute palette =~ "JetBrains"
    end

    test "the cookie banner's own block sets the vendor variables from tokens only" do
      css = File.read!("assets/css/cookieconsent.css")
      [_vendor, own] = String.split(css, "Everything above is the vendored", parts: 2)

      for variable <- ~w(--cc-bg --cc-primary-color --cc-btn-primary-bg --cc-btn-primary-color
                         --cc-btn-secondary-border-color --cc-toggle-on-bg --cc-overlay-bg
                         --cc-font-family --cc-link-color) do
        assert own =~ ~r/#{variable}:\s*[^;]*var\(--/, "#{variable} is not set from a token"
      end

      refute own =~ ~r/#[0-9a-fA-F]{3,8}\b/
      refute own =~ ~r/\b(rgb|rgba|hsl|oklch)\(/
      assert own =~ "font-family: var(--font-display)"
    end

    test "the error layout no longer uses the old logo or terminal colours" do
      for file <- Path.wildcard("lib/tr_web/controllers/error_html/*.heex") do
        source = File.read!(file)

        for old <- @old do
          refute source =~ old, "#{file} still uses #{old}"
        end
      end

      refute File.read!("assets/css/app.css") =~ ".logo-"
    end
  end
end
