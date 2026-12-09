defmodule TrWeb.LumenShellTest do
  use TrWeb.ConnCase, async: false

  import Phoenix.LiveViewTest
  import Tr.AccountsFixtures

  @statement "Know how the system works before you ship it."

  @app_pages [
    "/blog",
    "/en/blog/new-blog",
    "/labs",
    "/contact",
    "/about",
    "/privacy",
    "/blog/tags",
    "/blog/search",
    "/users/log_in"
  ]

  defp doc(conn, path), do: conn |> get(path) |> html_response(200) |> Floki.parse_document!()

  defp footer(document) do
    assert [footer] = Floki.find(document, "footer.lumen-foot")
    footer
  end

  defp hrefs(node), do: node |> Floki.find("a") |> Floki.attribute("href")

  defp body_tag(html) do
    [tag] = Regex.run(~r/<body[^>]*>/, html)
    tag
  end

  describe "every app page uses the shared shell" do
    for path <- @app_pages do
      test "#{path} renders the Lumen nav and footer, and no sidebar", %{conn: conn} do
        html = conn |> get(unquote(path)) |> html_response(200)
        document = Floki.parse_document!(html)

        assert html =~ ~s(class="lumen")

        # A post page also carries its table-of-contents navs, marked with data-toc; apart from those
        # there is exactly one labelled nav.
        assert [_] =
                 document
                 |> Floki.find("nav[aria-label]")
                 |> Enum.reject(&(Floki.attribute(&1, "data-toc") != []))

        assert Floki.text(footer(document)) =~ @statement
        refute html =~ ~s(id="sidebar")
        refute html =~ "sidebar-toggle"
        assert [_] = Floki.find(document, "main.lumen-main")
      end

      test "#{path} paints the canvas with lumen-body and no terminal colours", %{conn: conn} do
        tag = conn |> get(unquote(path)) |> html_response(200) |> body_tag()

        assert tag =~ "lumen-body"
        refute tag =~ "bg-terminal"
        refute tag =~ "zinc"
      end
    end

    test "the home page body has lumen-body too", %{conn: conn} do
      tag = conn |> get(~p"/") |> html_response(200) |> body_tag()

      assert tag =~ "lumen-body"
      refute tag =~ "bg-terminal"
    end

    test "app pages emit the palette data once", %{conn: conn} do
      html = conn |> get(~p"/blog") |> html_response(200)

      assert [_] = Regex.scan(~r/id="tr-post-index"/, html)
      assert [_] = Regex.scan(~r/id="tr-labs-index"/, html)
    end

    test "the nav opens the search palette and toggles the theme", %{conn: conn} do
      [nav] = conn |> doc(~p"/blog") |> Floki.find("nav.lumen-nav__pill")

      assert [_] = Floki.find(nav, "button[data-open-palette]")
      assert nav |> Floki.raw_html() =~ "toogle-darkmode"
    end

    test "the nav lists the sections, with products on the home page", %{conn: conn} do
      [nav] = conn |> doc(~p"/es/blog") |> Floki.find("nav.lumen-nav__pill")

      assert hrefs(nav) == [
               "/es",
               "/es#products",
               "/es/blog",
               "/es/labs",
               "/es/about",
               "/es/contact",
               "/en/blog"
             ]
    end

    test "the nav marks the current section", %{conn: conn} do
      [nav] = conn |> doc(~p"/en/blog/new-blog") |> Floki.find("nav.lumen-nav__pill")

      assert nav |> Floki.find("a[aria-current='page']") |> Floki.attribute("href") == [
               "/en/blog"
             ]
    end

    test "the home page products link stays an in-page anchor", %{conn: conn} do
      [nav] = conn |> doc(~p"/en") |> Floki.find("nav.lumen-nav__pill")

      assert "#products" in hrefs(nav)
    end
  end

  describe "footer line" do
    test "carries the site links on an app page", %{conn: conn} do
      links = conn |> doc(~p"/blog") |> footer() |> hrefs()

      for href <- ~w(/en/blog /en/blog/tags /en/index.xml https://github.com/segfaultpw
                     /en/contact /en/privacy /es/blog) do
        assert href in links, "footer is missing #{href}"
      end
    end

    test "carries the cookie preferences link", %{conn: conn} do
      [link] = conn |> doc(~p"/blog") |> footer() |> Floki.find("#cookie-consent-preferences")

      assert Floki.attribute(link, "data-cc") == ["show-preferencesModal"]
      assert Floki.attribute(link, "phx-update") == ["ignore"]
    end

    test "signed out on an app page offers log in and register", %{conn: conn} do
      links = conn |> doc(~p"/blog") |> footer() |> hrefs()

      assert "/en/users/log_in" in links
      assert "/en/users/register" in links
      refute Enum.any?(links, &(&1 =~ "/users/settings"))
      refute Enum.any?(links, &(&1 =~ "/users/log_out"))
    end

    test "signed in on an app page shows the email, settings and log out", %{conn: conn} do
      user = user_fixture()
      document = conn |> log_in_user(user) |> doc(~p"/blog")
      footer = footer(document)

      assert Floki.text(footer) =~ user.email
      assert "/en/users/settings" in hrefs(footer)
      assert [email] = Floki.find(footer, "a.lumen-foot__email")
      assert Floki.attribute(email, "href") == ["/en/users/settings"]
      assert [log_out] = Floki.find(footer, "a[href='/users/log_out']")
      assert Floki.attribute(log_out, "data-method") == ["delete"]
      refute Enum.any?(hrefs(footer), &(&1 =~ "/users/log_in"))
      refute Enum.any?(hrefs(footer), &(&1 =~ "/users/register"))
      refute Enum.any?(hrefs(footer), &(&1 =~ "/admin/dashboard"))
    end

    test "an admin also gets the dashboard link", %{conn: conn} do
      admin = admin_user_fixture()
      links = conn |> log_in_user(admin) |> doc(~p"/blog") |> footer() |> hrefs()

      assert Enum.any?(links, &String.starts_with?(&1, "/admin/dashboard"))
    end

    test "an admin on the home page gets the dashboard link as well", %{conn: conn} do
      admin = admin_user_fixture()
      links = conn |> log_in_user(admin) |> doc(~p"/en") |> footer() |> hrefs()

      assert Enum.any?(links, &String.starts_with?(&1, "/admin/dashboard"))
    end

    test "signed out, every page but home offers log in and register", %{conn: conn} do
      for path <- @app_pages ++ ["/es/blog", "/es/about", "/en/labs"] do
        links = conn |> doc(path) |> footer() |> hrefs()

        assert Enum.any?(links, &String.ends_with?(&1, "/users/log_in")), "#{path} has no log in"

        assert Enum.any?(links, &String.ends_with?(&1, "/users/register")),
               "#{path} has no register"
      end

      for path <- ["/", "/en", "/es"] do
        html = conn |> get(path) |> html_response(200)
        refute html =~ "/users/log_in", "#{path} offers log in"
        refute html =~ "/users/register", "#{path} offers register"
      end
    end

    test "signed out on the home page there is no log in or register link", %{conn: conn} do
      html = conn |> get(~p"/") |> html_response(200)

      refute html =~ "/users/log_in"
      refute html =~ "/users/register"
    end

    test "the footer statement is the same on the home page", %{conn: conn} do
      assert conn |> doc(~p"/en") |> footer() |> Floki.text() =~ @statement
    end
  end

  describe "language link" do
    defp language_href(document, other) do
      [nav] = Floki.find(document, "nav.lumen-nav__pill")
      [href] = nav |> Floki.find("a[hreflang='#{other}']") |> Floki.attribute("href")
      href
    end

    test "on a post points to the same post in the other language", %{conn: conn} do
      assert conn |> doc("/en/blog/new-blog") |> language_href("es") == "/es/blog/new-blog"
    end

    test "on /blog points to /es/blog", %{conn: conn} do
      assert conn |> doc("/blog") |> language_href("es") == "/es/blog"
    end

    test "on /es/contact points to /en/contact", %{conn: conn} do
      assert conn |> doc("/es/contact") |> language_href("en") == "/en/contact"
    end

    test "on a controller page swaps the locale too", %{conn: conn} do
      assert conn |> doc("/es/about") |> language_href("en") == "/en/about"
      assert conn |> doc("/blog/tags") |> language_href("es") == "/es/blog/tags"
    end

    test "the footer language link matches the nav", %{conn: conn} do
      links = conn |> doc("/es/blog/new-blog") |> footer() |> hrefs()

      assert "/en/blog/new-blog" in links
    end

    test "on the home page points to the other home page", %{conn: conn} do
      assert conn |> doc("/") |> language_href("es") == "/es"
      assert conn |> doc("/es") |> language_href("en") == "/en"
    end

    test "a connected LiveView keeps the same-page link", %{conn: conn} do
      {:ok, lv, _html} = live(conn, "/en/blog/new-blog")

      assert lv |> element("nav.lumen-nav__pill a[hreflang='es']") |> render() =~
               ~s(href="/es/blog/new-blog")
    end

    test "a connected LiveView without a locale segment gets one", %{conn: conn} do
      {:ok, lv, _html} = live(conn, "/labs")

      assert lv |> element("nav.lumen-nav__pill a[hreflang='es']") |> render() =~
               ~s(href="/es/labs")
    end

    test "keeps the query string, in the nav and the footer alike", %{conn: conn} do
      document = doc(conn, "/en/blog/search?q=kubernetes")

      assert language_href(document, "es") == "/es/blog/search?q=kubernetes"
      assert "/es/blog/search?q=kubernetes" in (document |> footer() |> hrefs())

      {:ok, lv, _html} = live(conn, "/en/blog/search?q=kubernetes")

      assert lv |> element("nav.lumen-nav__pill a[hreflang='es']") |> render() =~
               ~s(href="/es/blog/search?q=kubernetes")
    end

    test "a crafted request path still links into the site", %{conn: conn} do
      for path <- ["//evil.com", "/en//x", "/en//evil.com", "/%5Cevil.com", "/en/%5C%5Cevil.com"] do
        conn = get(conn, path)
        document = Floki.parse_document!(conn.resp_body)
        [nav] = Floki.find(document, "nav.lumen-nav__pill")
        [href] = nav |> Floki.find("a[hreflang]") |> Floki.attribute("href")

        assert href =~ ~r{^/(en|es)(/|$)}, "#{path} links its language switch to #{href}"
        refute href =~ "//"
      end
    end

    test "a signed-in LiveView in an auth live_session links to the same page", %{conn: conn} do
      conn = log_in_user(conn, user_fixture())
      {:ok, lv, html} = live(conn, "/en/users/settings")

      assert html =~ ~s(href="/es/users/settings")

      assert lv |> element("nav.lumen-nav__pill a[hreflang='es']") |> render() =~
               ~s(href="/es/users/settings")

      {:ok, es_lv, _html} = live(conn, "/es/users/settings")

      assert es_lv |> element("nav.lumen-nav__pill a[hreflang='en']") |> render() =~
               ~s(href="/en/users/settings")
    end
  end

  describe "Layouts components" do
    alias TrWeb.Layouts

    test "lumen_footer hides log in and register when show_auth_links is false" do
      html =
        render_component(&Layouts.lumen_footer/1,
          locale: "en",
          other_locale: "es",
          other_locale_path: "/es",
          current_user: nil,
          show_auth_links: false
        )

      refute html =~ "/users/log_in"
      refute html =~ "/users/register"
    end

    test "lumen_footer still shows a signed-in visitor's account links when show_auth_links is false" do
      user = %Tr.Accounts.User{email: "reader@example.com", admin: false}

      html =
        render_component(&Layouts.lumen_footer/1,
          locale: "es",
          other_locale: "en",
          other_locale_path: "/en",
          current_user: user,
          show_auth_links: false
        )

      assert html =~ "reader@example.com"
      assert html =~ ~s(href="/es/users/settings")
      assert html =~ ~s(href="/users/log_out")
    end

    test "lumen_palette_data emits both indexes for the locale" do
      document =
        render_component(&Layouts.lumen_palette_data/1, locale: "es") |> Floki.parse_fragment!()

      index = fn id ->
        [script] = Floki.find(document, "script##{id}")
        script |> Floki.text(js: true) |> Jason.decode!()
      end

      posts = index.("tr-post-index")
      tracks = index.("tr-labs-index")

      assert length(posts) == length(Tr.Blog.posts("es"))
      assert Enum.all?(posts, &String.starts_with?(&1["u"], "/es/blog/"))
      assert tracks != []
      assert Enum.all?(tracks, &String.starts_with?(&1["u"], "/es/labs#track-"))
    end
  end
end
