defmodule TrWeb.HomeControllerTest do
  use TrWeb.ConnCase, async: false

  import Phoenix.LiveViewTest
  import Tr.AccountsFixtures

  @title "SegFault: security-first software, understood in depth"

  defp base, do: TrWeb.Endpoint.url()

  defp json_ld(body) do
    [script] =
      body
      |> Floki.parse_document!()
      |> Floki.find(~s(script[type="application/ld+json"]))

    script |> Floki.text(js: true) |> Jason.decode!()
  end

  describe "GET / and GET /en" do
    for path <- ["/", "/en"] do
      test "#{path} renders the English company page", %{conn: conn} do
        body = conn |> get(unquote(path)) |> html_response(200)

        assert body =~ "Security-first software,"
        assert body =~ "understood"
        assert body =~ ~s(class="lumen")
        assert body =~ "https://www.sreagent.app"
        assert body =~ "https://fretcade.com"
        assert body =~ ~s(href="/en/contact")
        assert body =~ ~s(href="/en/blog")
        assert body =~ ~s(href="/es")
      end
    end

    test "external product links carry rel noopener", %{conn: conn} do
      body = conn |> get(~p"/") |> html_response(200)

      for url <- ["https://www.sreagent.app", "https://fretcade.com"] do
        assert body =~ ~r/<a[^>]*href="#{Regex.escape(url)}"[^>]*rel="noopener"/s or
                 body =~ ~r/<a[^>]*rel="noopener"[^>]*href="#{Regex.escape(url)}"/s
      end
    end

    test "product screenshots declare dimensions and load lazily", %{conn: conn} do
      body = conn |> get(~p"/") |> html_response(200)

      assert body =~ ~r/<img[^>]*sreagent-investigation[^>]*>/s
      assert body =~ ~r/<img[^>]*fretcade-player[^>]*>/s

      [sreagent] = Regex.run(~r/<img[^>]*sreagent-investigation[^>]*>/s, body)
      assert sreagent =~ ~s(width="1600")
      assert sreagent =~ ~s(height="1000")
      assert sreagent =~ ~s(loading="lazy")
      assert sreagent =~ ~s(decoding="async")

      [fretcade] = Regex.run(~r/<img[^>]*fretcade-player[^>]*>/s, body)
      assert fretcade =~ ~s(width="876")
      assert fretcade =~ ~s(height="784")
      assert fretcade =~ ~s(loading="lazy")
      assert fretcade =~ ~s(decoding="async")
    end

    test "the about section links to the about page", %{conn: conn} do
      body = conn |> get(~p"/") |> html_response(200)

      assert body =~ "Gabriel Garrido"
      assert body =~ ~s(href="/en/about")
    end
  end

  describe "GET /es" do
    test "links to the Spanish pages and back to English", %{conn: conn} do
      conn = get(conn, ~p"/es")
      body = html_response(conn, 200)

      assert body =~ ~s(href="/es/contact")
      assert body =~ ~s(href="/es/blog")
      assert body =~ ~s(href="/en")
    end

    test "renders the Spanish copy and none of the English", %{conn: conn} do
      body = conn |> get(~p"/es") |> html_response(200)

      assert body =~ "Software con la seguridad primero,"
      assert body =~ ~r/<span class="lumen-verb">\s*entendido\s*<\/span>\s*en profundidad\./
      assert body =~ "Ver productos"
      assert body =~ "Contactanos"
      assert body =~ "La seguridad primero."
      assert body =~ "Entendido en profundidad."
      assert body =~ "Entendé cómo funciona el sistema antes de publicarlo."

      refute body =~ "View products"
      refute body =~ "Contact us"
      refute body =~ "Security-first software,"
      refute body =~ "Security first."
      refute body =~ "Know how the system works"
      refute body =~ "Visit sreagent.app"
      refute body =~ "All security posts"
    end

    test "the share description is Spanish", %{conn: conn} do
      body = conn |> get(~p"/es") |> html_response(200)

      refute body =~ "Segfault is an independent software company."
      assert body =~ ~r/<meta name="description" content="[^"]*Segfault es/
    end
  end

  describe "single segments that are not a language" do
    test "/fr and /no-such-page get the 404 page, not the home page", %{conn: conn} do
      for path <- ~w(/fr /no-such-page /admin /EN) do
        conn = get(conn, path)
        body = html_response(conn, 404)

        refute body =~ "Security-first software,", "#{path} served the home page"
        document = Floki.parse_document!(body)
        assert [_] = Floki.find(document, ".lumen-eyebrow .lumen-addr")
        assert [_] = Floki.find(document, "main h1.lumen-page-title")
      end
    end

    test "/, /en and /es are still the home page", %{conn: conn} do
      for path <- ~w(/ /en /es /en/ /?locale=fr) do
        assert conn |> get(path) |> html_response(200) =~ "lumen-hero",
               "#{path} is no longer the home page"
      end
    end
  end

  describe "routes that share the single-segment shape" do
    test "the blog index is still the blog, not the home page", %{conn: conn} do
      body = conn |> get(~p"/blog") |> html_response(200)

      refute body =~ "Security-first software,"
      assert body =~ "DevOps, Linux, Containers, Kubernetes, and cloud technologies."
      assert body =~ ~s(data-role="featured")
    end

    test "labs, contact and the xml and text feeds are not shadowed", %{conn: conn} do
      refute conn |> get("/labs") |> html_response(200) =~ "Security-first software,"
      refute conn |> get("/contact") |> html_response(200) =~ "Security-first software,"
      assert conn |> get("/llms.txt") |> response(200) =~ "# SegFault"
      assert conn |> get("/sitemap.xml") |> response(200) =~ "<urlset"
      assert conn |> get("/index.xml") |> response(200) =~ "<rss"
      assert conn |> get("/index.json") |> response(200) =~ "jsonfeed"
    end
  end

  describe "head" do
    test "title, canonical and hreflang for / and /en", %{conn: conn} do
      for path <- ["/", "/en"] do
        body = conn |> get(path) |> html_response(200)

        assert body =~ ~r/<title[^>]*>[^<]*#{Regex.escape(@title)}/
        assert body =~ ~s(rel="canonical" href="#{base()}/en")
        assert body =~ ~s(hreflang="en" href="#{base()}/en")
        assert body =~ ~s(hreflang="es" href="#{base()}/es")
        assert body =~ ~s(property="og:url" content="#{base()}/en")
      end
    end

    test "the title is Spanish on /es", %{conn: conn} do
      body = conn |> get(~p"/es") |> html_response(200)

      assert body =~
               ~r/<title[^>]*>[^<]*SegFault: software con la seguridad primero, entendido en profundidad/

      refute body =~ ~r/<title[^>]*>[^<]*#{Regex.escape(@title)}/
    end

    test "canonical is the Spanish page on /es", %{conn: conn} do
      body = conn |> get(~p"/es") |> html_response(200)

      assert body =~ ~s(rel="canonical" href="#{base()}/es")
      assert body =~ ~s(hreflang="en" href="#{base()}/en")
      assert body =~ ~s(hreflang="es" href="#{base()}/es")
    end

    test "share image is the home card and the description is the company one", %{conn: conn} do
      body = conn |> get(~p"/") |> html_response(200)

      assert body =~ ~r/property="og:image" content="[^"]*\/images\/og-home\.png"/
      assert body =~ "Segfault is an independent software company."
    end

    test "structured data is an Organization, not a TechArticle", %{conn: conn} do
      body = conn |> get(~p"/") |> html_response(200)

      assert body =~ ~s("@type":"Organization")
      assert body =~ ~s("name":"SegFault")
      assert body =~ ~s("founder":{"@type":"Person","name":"Gabriel Garrido"})
      # The owner's logo (2026-12-08) replaced the favicon-sized mark as the Organization logo.
      assert String.ends_with?(json_ld(body)["logo"], "/images/segfault-logo.png")
      refute body =~ "TechArticle"
    end

    test "the Organization url is the site root and sameAs lists GitHub, in both languages", %{
      conn: conn
    } do
      for path <- ["/en", "/es"] do
        organization = conn |> get(path) |> html_response(200) |> json_ld()

        assert organization["@type"] == "Organization"
        assert organization["url"] == base()
        assert organization["sameAs"] == ["https://github.com/segfaultpw"]
      end
    end

    test "the language link shows its code and has no aria-label that hides it", %{conn: conn} do
      for {path, code, other} <- [{"/en", "ES", "es"}, {"/es", "EN", "en"}] do
        body = conn |> get(path) |> html_response(200)

        [link] =
          body
          |> Floki.parse_document!()
          |> Floki.find("nav.lumen-nav__pill a[hreflang='#{other}']")

        assert Floki.text(link) |> String.trim() == code
        assert Floki.attribute(link, "aria-label") == []
        assert Floki.attribute(link, "lang") == [other]
      end
    end

    test "no donation prompt on any page: the widget and the support links are gone", %{
      conn: conn
    } do
      {:ok, _lv, post} = live(conn, ~p"/en/blog/new-blog")

      pages =
        for path <- ~w(/ /en /es /en/blog /es/blog /en/blog/new-blog /es/blog/new-blog /en/labs
                       /en/contact /en/blog/tags /en/no-such/page /en/about /es/about),
            do: {path, conn |> get(path) |> Map.fetch!(:resp_body)}

      for {path, body} <- [{"/en/blog/new-blog (connected)", post} | pages] do
        for prompt <- [
              "buymeacoffee",
              "BMC-Widget",
              "Buy Me a Coffee",
              "Support this blog",
              "Apoyá este blog",
              "github.com/sponsors/kainlite\""
            ] do
          refute body =~ prompt, "#{path} still has #{prompt}"
        end
      end
    end

    test "preloads the headline font", %{conn: conn} do
      body = conn |> get(~p"/") |> html_response(200)

      assert body =~ ~r/<link[^>]*rel="preload"[^>]*as="font"[^>]*>/s
      assert body =~ ~r/rel="preload"[^>]*instrument-serif-latin-400\.woff2/s
      assert body =~ ~r/rel="preload"[^>]*type="font\/woff2"[^>]*crossorigin/s
    end

    test "a blog post keeps TechArticle and preloads nothing", %{conn: conn} do
      body = conn |> get(~p"/en/blog/new-blog") |> html_response(200)

      assert body =~ "TechArticle"
      refute body =~ ~s(rel="preload")
    end
  end

  describe "proof posts" do
    test "links the configured posts that exist, at most eight each, and nothing else", %{
      conn: conn
    } do
      body = conn |> get(~p"/en") |> html_response(200)

      published = MapSet.new(Tr.Blog.posts("en"), & &1.id)
      proof_ids = Tr.Company.proof_post_ids(:security) ++ Tr.Company.proof_post_ids(:depth)

      expected =
        Enum.flat_map([:security, :depth], fn principle ->
          principle
          |> Tr.Company.proof_post_ids()
          |> Enum.filter(&MapSet.member?(published, &1))
          |> Enum.take(8)
        end)

      assert "devops-from-zero-to-hero-observability" in expected
      assert body =~ ~s(href="/en/blog/devops-from-zero-to-hero-observability")

      # The shared footer links the tag index, which shares the /blog/ prefix but is not a post.
      linked =
        ~r/href="\/en\/blog\/([^"\/]+)"/
        |> Regex.scan(body, capture: :all_but_first)
        |> List.flatten()
        |> Enum.reject(&(&1 == "tags"))

      assert body =~ ~s(href="/en/blog/tags")
      assert Enum.sort(linked) == Enum.sort(expected)

      for id <- proof_ids -- expected do
        refute body =~ ~s(href="/en/blog/#{id}")
      end
    end

    test "each list is followed by a link to all of its posts, in each language", %{conn: conn} do
      for {locale, security, all} <- [
            {"en", "All security posts", "All posts"},
            {"es", "Todos los artículos de seguridad", "Todos los artículos"}
          ] do
        [section] =
          conn
          |> get("/#{locale}")
          |> html_response(200)
          |> Floki.parse_document!()
          |> Floki.find("section.lumen-why")

        [security_link] = Floki.find(section, "a[href='/#{locale}/blog/tags/security']")
        [all_link] = Floki.find(section, "a[href='/#{locale}/blog']")

        assert Floki.text(security_link) =~ security
        assert Floki.text(all_link) =~ all
      end
    end

    test "the security list shows the first article and comes before the depth list", %{
      conn: conn
    } do
      body = conn |> get(~p"/en") |> html_response(200)

      {security_at, _} =
        :binary.match(
          body,
          ~s(href="/en/blog/breaking-and-defending-kubernetes-attacking-your-own-cluster")
        )

      {depth_at, _} =
        :binary.match(body, ~s(href="/en/blog/devops-from-zero-to-hero-incident-response"))

      assert security_at < depth_at
    end

    test "link text drops the series prefix", %{conn: conn} do
      body = conn |> get(~p"/en") |> html_response(200)

      refute body =~ ">DevOps from Zero to Hero:"
      refute body =~ ">Breaking and Defending Kubernetes:"
    end

    test "Spanish page links the Spanish posts", %{conn: conn} do
      body = conn |> get(~p"/es") |> html_response(200)

      assert body =~ ~s(href="/es/blog/devops-from-zero-to-hero-observability")
      refute body =~ ~s(href="/en/blog/devops-from-zero-to-hero-observability")
    end
  end

  describe "testimonials" do
    test "render nothing by default", %{conn: conn} do
      body = conn |> get(~p"/") |> html_response(200)

      refute body =~ "lumen-quote"
    end

    test "render when the conn carries testimonials", %{conn: conn} do
      testimonial = %{
        quote: "It found the cause first.",
        name: "Ada Vega",
        role: "SRE lead",
        company: "Example Co",
        product: "sreagent"
      }

      body =
        conn
        |> Plug.Conn.assign(:testimonials, [testimonial])
        |> get(~p"/")
        |> html_response(200)

      assert body =~ "lumen-quote"
      assert body =~ "lumen-quote__text"
      assert body =~ "lumen-quote__who"
      assert body =~ "It found the cause first."
      assert body =~ "Ada Vega"
      assert body =~ "SRE lead"
      assert body =~ "Example Co"

      [caption] =
        body |> Floki.parse_document!() |> Floki.find("figcaption.lumen-quote__who")

      assert Floki.text(caption) =~ ~r/Ada Vega,\s*SRE lead,\s*Example Co\s*·\s*sreagent/
    end
  end

  describe "account links" do
    test "signed out shows none", %{conn: conn} do
      body = conn |> get(~p"/") |> html_response(200)

      refute body =~ "/users/log_in"
      refute body =~ "/users/register"
      refute body =~ "/users/settings"
      refute body =~ "/users/log_out"
    end

    test "signed in shows the email, settings and log out", %{conn: conn} do
      user = user_fixture()
      body = conn |> log_in_user(user) |> get(~p"/") |> html_response(200)

      assert body =~ user.email
      assert body =~ "/users/settings"
      assert body =~ "/users/log_out"
      assert body =~ ~s(data-method="delete")
    end
  end

  describe "flash" do
    test "a flash set before the request is rendered", %{conn: conn} do
      body =
        conn
        |> Phoenix.ConnTest.init_test_session(%{})
        |> Phoenix.Controller.fetch_flash()
        |> Phoenix.Controller.put_flash(:info, "Logged out successfully.")
        |> get(~p"/")
        |> html_response(200)

      assert body =~ "Logged out successfully."
      assert body =~ "lumen-flash"
    end
  end

  describe "layout" do
    test "footer carries the cookie preferences link", %{conn: conn} do
      body = conn |> get(~p"/") |> html_response(200)

      assert body =~ ~s(id="cookie-consent-preferences")
      assert body =~ ~s(data-cc="show-preferencesModal")
      assert body =~ ~s(phx-update="ignore")
    end

    test "the nav has an accessible name in each language", %{conn: conn} do
      assert conn |> get(~p"/en") |> html_response(200) =~ ~r/<nav[^>]*aria-label="Main"/
      assert conn |> get(~p"/es") |> html_response(200) =~ ~r/<nav[^>]*aria-label="Principal"/
    end

    test "nav exposes search and the theme toggle", %{conn: conn} do
      body = conn |> get(~p"/") |> html_response(200)

      assert body =~ "data-open-palette"
      assert body =~ "toogle-darkmode"
    end

    test "emits the palette data", %{conn: conn} do
      body = conn |> get(~p"/") |> html_response(200)

      assert body =~ ~s(id="tr-post-index")
      assert body =~ ~s(id="tr-labs-index")
    end
  end

  describe "document language" do
    test "/ and /en are English", %{conn: conn} do
      assert conn |> get("/") |> html_response(200) =~ ~s(<html lang="en")
      assert conn |> get("/en") |> html_response(200) =~ ~s(<html lang="en")
    end

    test "/es is Spanish", %{conn: conn} do
      assert conn |> get("/es") |> html_response(200) =~ ~s(<html lang="es")
    end

    test "an unknown locale is a 404 page in English", %{conn: conn} do
      assert conn |> get("/fr") |> html_response(404) =~ ~s(<html lang="en")
    end

    test "a blog page follows the locale in the path", %{conn: conn} do
      assert conn |> get("/es/blog") |> html_response(200) =~ ~s(<html lang="es")
      assert conn |> get("/es/blog/new-blog") |> html_response(200) =~ ~s(<html lang="es")
      assert conn |> get("/en/blog/new-blog") |> html_response(200) =~ ~s(<html lang="en")
      assert conn |> get("/blog") |> html_response(200) =~ ~s(<html lang="en")
    end
  end

  describe "page canvas" do
    test "the home body carries the lumen-body class next to the base classes", %{conn: conn} do
      body = conn |> get(~p"/") |> html_response(200)

      [tag] = Regex.run(~r/<body[^>]*>/, body)
      assert tag =~ "lumen-body"
      assert tag =~ "font-sans"
    end

    test "a blog page gets the same canvas now that every page shares the shell", %{conn: conn} do
      body = conn |> get(~p"/en/blog/new-blog") |> html_response(200)

      [tag] = Regex.run(~r/<body[^>]*>/, body)
      assert tag =~ "lumen-body"
      assert tag =~ "font-sans"
      refute tag =~ "bg-terminal"
    end
  end

  describe "memory map diagram" do
    test "is a labelled image with the fault address", %{conn: conn} do
      body = conn |> get(~p"/") |> html_response(200)

      assert body =~ "0x0000DEAD"
      assert body =~ "UNMAPPED"
      assert body =~ "STACK"
      assert body =~ "HEAP"
      assert body =~ "DATA"
      assert body =~ "TEXT"

      [svg] = Regex.run(~r/<svg[^>]*lumen-map[^>]*>/s, body)
      assert svg =~ ~s(role="img")
      assert svg =~ ~r/aria-label="[^"]+"/
    end
  end
end
