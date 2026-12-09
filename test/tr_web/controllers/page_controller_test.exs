defmodule TrWeb.PageControllerTest do
  use TrWeb.ConnCase, async: false

  test "GET /", %{conn: conn} do
    conn = get(conn, ~p"/")

    assert html_response(conn, 200) =~ "Security-first software,"
  end

  test "GET /blog", %{conn: conn} do
    conn = get(conn, ~p"/blog")

    assert html_response(conn, 200) =~
             "DevOps, Linux, Containers, Kubernetes, and cloud technologies."
  end

  describe "GET /sitemap.xml" do
    test "accesses the sitemap in format xml", %{conn: conn} do
      conn = get(conn, "/sitemap.xml")

      assert response_content_type(conn, :xml)

      body = response(conn, 200)
      assert body =~ "<urlset"
      assert body =~ "sitemaps.org/schemas/sitemap/0.9"
      assert body =~ "/en/blog/new-blog"
      assert body =~ "hreflang"
      assert body =~ "<loc>https://segfault.pw/en/contact</loc>"
    end

    test "lists the home page first, with both languages and a default", %{conn: conn} do
      body = conn |> get("/sitemap.xml") |> response(200)

      assert [_, home] =
               Regex.run(~r{<url>\s*<loc>https://segfault.pw/en</loc>(.*?)</url>}s, body)

      assert home =~ ~s(hreflang="en" href="https://segfault.pw/en")
      assert home =~ ~s(hreflang="es" href="https://segfault.pw/es")
      assert home =~ ~s(hreflang="x-default" href="https://segfault.pw/en")
      assert home =~ "<changefreq>weekly</changefreq>"
      assert home =~ "<priority>1.0</priority>"

      {home_at, _} = :binary.match(body, "<loc>https://segfault.pw/en</loc>")
      {blog_at, _} = :binary.match(body, "<loc>https://segfault.pw/en/blog</loc>")
      assert home_at < blog_at
    end

    test "the blog entry ranks below the home page", %{conn: conn} do
      body = conn |> get("/sitemap.xml") |> response(200)

      assert [_, blog] =
               Regex.run(~r{<loc>https://segfault.pw/en/blog</loc>(.*?)</url>}s, body)

      assert blog =~ "<priority>0.9</priority>"
    end

    test "accesses the RSS feed in format xml", %{conn: conn} do
      conn = get(conn, "/index.xml")

      assert response_content_type(conn, :xml)

      body = response(conn, 200)

      assert String.match?(
               body,
               ~r/<link>.*\/blog\/new-blog<\/link>/
             )

      # The feed must carry the full post body via content:encoded so that
      # off-site consumers (RSS readers, Substack import) get the whole article
      # and not just the short description.
      assert body =~ "xmlns:content=\"http://purl.org/rss/1.0/modules/content/\""
      assert body =~ "<content:encoded>"
      assert body =~ "This is my new blog"
    end

    test "RSS content:encoded rewrites root-relative image paths to absolute URLs", %{conn: conn} do
      conn = get(conn, "/index.xml")

      body = response(conn, 200)
      base = TrWeb.Endpoint.url()

      # Post bodies reference images as /images/... ; in the exported feed these
      # must be absolute so they render off-site (e.g. when imported to Substack).
      refute body =~ "src=\"/images/"
      assert body =~ "src=\"#{base}/images/"
    end

    test "get all tags", %{conn: conn} do
      conn = get(conn, ~p"/blog/tags")

      assert response(conn, 200) =~ "kubernetes"
      assert response(conn, 200) =~ "elixir"
      assert response(conn, 200) =~ "vim"
    end

    test "filters by tag", %{conn: conn} do
      conn = get(conn, ~p"/blog/tags/elixir")

      assert response(conn, 200) =~ "RSS is not dead yet"
    end

    test "the tags index lists every tag as a kit tag link with its post count", %{conn: conn} do
      document = conn |> get(~p"/en/blog/tags") |> html_response(200) |> Floki.parse_document!()

      assert [title] = Floki.find(document, "main h1.lumen-page-title")
      assert Floki.text(title) |> String.trim() == "Tags"

      links = Floki.find(document, "main a.lumen-tag")
      assert length(links) == length(Tr.Blog.all_tags())

      [kubernetes] = Floki.find(document, ~s|main a.lumen-tag[href="/en/blog/tags/kubernetes"]|)
      count = Enum.count(Tr.Blog.by_tag("en", "kubernetes"))

      assert kubernetes |> Floki.find(".lumen-meta") |> Floki.text() |> String.trim() ==
               Integer.to_string(count)
    end

    test "the Spanish tags index links the Spanish tag pages", %{conn: conn} do
      document = conn |> get(~p"/es/blog/tags") |> html_response(200) |> Floki.parse_document!()

      hrefs = document |> Floki.find("main a.lumen-tag") |> Floki.attribute("href")
      assert hrefs != []
      assert Enum.all?(hrefs, &String.starts_with?(&1, "/es/blog/tags/"))
      assert document |> Floki.find("main h1") |> Floki.text() =~ "Etiquetas"
    end

    test "a tag page titles itself with the tag and lists its posts as rows", %{conn: conn} do
      document =
        conn |> get(~p"/en/blog/tags/security") |> html_response(200) |> Floki.parse_document!()

      assert document |> Floki.find("main h1.lumen-page-title") |> Floki.text() =~ "security"
      assert [_] = Floki.find(document, ~s|main header a[href="/en/blog/tags"]|)

      posts = Tr.Blog.by_tag("en", "security")
      rows = Floki.find(document, "#posts article")
      assert length(rows) == length(posts)

      newest_first = posts |> Enum.sort_by(& &1.date, {:desc, Date}) |> Enum.map(& &1.id)
      assert Enum.flat_map(rows, &Floki.attribute(&1, "id")) == newest_first

      for post <- posts do
        assert [_] =
                 Floki.find(
                   document,
                   ~s|#posts article[id="#{post.id}"] h2 a[href="/en/blog/#{post.id}"]|
                 )
      end
    end

    test "fetch privacy page", %{conn: conn} do
      conn = get(conn, ~p"/privacy")

      # Compare the words, not the template's source indentation.
      text = conn |> response(200) |> String.replace(~r/\s+/, " ")

      assert text =~
               "The examples, code snippets, and blog articles provided herein are offered for educational or illustrative purposes only."
    end

    test "fetch about page", %{conn: conn} do
      conn = get(conn, ~p"/about")

      assert response(conn, 200) =~ "Gabriel Garrido"
      assert response(conn, 200) =~ "About the blog"
    end

    test "about page points to the contact form instead of exposing an email address", %{
      conn: conn
    } do
      body = conn |> get(~p"/about") |> response(200)

      assert body =~ ~s(href="/en/contact")
      refute body =~ "mailto:"
      refute body =~ "@segfault.pw"
    end

    test "privacy page points to the contact form instead of exposing an email address", %{
      conn: conn
    } do
      body = conn |> get(~p"/privacy") |> response(200)

      assert body =~ ~s(href="/en/contact")
      refute body =~ "mailto:"
      refute body =~ "@segfault.pw"
      refute body =~ "@techsquad.rocks"
    end

    test "localized about and privacy pages link to the localized contact form", %{conn: conn} do
      assert conn |> get(~p"/es/about") |> response(200) =~ ~s(href="/es/contact")
      assert conn |> get(~p"/es/privacy") |> response(200) =~ ~s(href="/es/contact")
    end
  end

  describe "GET /llms.txt" do
    test "serves llms.txt with correct format", %{conn: conn} do
      conn = get(conn, "/llms.txt")

      body = response(conn, 200)
      assert response_content_type(conn, :text)
      assert body =~ "# SegFault"
      assert body =~ "Gabriel Garrido"
      assert body =~ "## DevOps from Zero to Hero Series"
      assert body =~ "## SRE Series"
      assert body =~ "## Optional"
    end

    test "opens by describing the company, not just the blog", %{conn: conn} do
      body = conn |> get("/llms.txt") |> response(200)

      assert body =~
               "> Segfault is an independent software company. It builds the products listed below"

      assert body =~ "publishes\n> a technical blog by Gabriel Garrido"
      refute body =~ "> Technical blog by Gabriel Garrido"
    end

    test "lists the products before the blog description and the series", %{conn: conn} do
      body = conn |> get("/llms.txt") |> response(200)

      assert body =~ "## Products"
      assert body =~ "sreagent"
      assert body =~ "https://www.sreagent.app"
      assert body =~ "fretcade"
      assert body =~ "https://fretcade.com"

      {products_at, _} = :binary.match(body, "## Products")
      {blog_at, _} = :binary.match(body, "## Blog")
      {series_at, _} = :binary.match(body, "## DevOps from Zero to Hero Series")
      {features_at, _} = :binary.match(body, "The blog features two comprehensive series")

      assert products_at < blog_at
      assert blog_at < features_at
      assert features_at < series_at
    end

    test "has one line per product with its English description", %{conn: conn} do
      body = conn |> get("/llms.txt") |> response(200)

      products = Gettext.with_locale(TrWeb.Gettext, "en", &Tr.Company.products/0)

      for product <- products do
        assert body =~ "- [#{product.name}](#{product.url}): #{product.description}"
      end
    end
  end

  describe "GET /index.json" do
    test "accesses the sitemap in format json", %{conn: conn} do
      conn = get(conn, "/en/index.json")
      assert response_content_type(conn, :json)

      assert String.match?(
               response(conn, 200),
               ~r/{\"version\":\"https\:\/\/jsonfeed.org\/version\/1\.1\"\,\"description\"\:\"Learn about DevOps\, Linux\,/
             )
    end
  end

  describe "assets/js/app.js" do
    setup do
      %{js: File.read!("assets/js/app.js")}
    end

    test "neither cookie banner title is a greeting, both are Cookies", %{js: js} do
      refute js =~ "Hello blogger!"
      refute js =~ "Hola!"

      titles =
        ~r/consentModal:\s*\{\s*title:\s*"([^"]*)"/
        |> Regex.scan(js, capture: :all_but_first)
        |> List.flatten()

      assert titles == ["Cookies", "Cookies"]
    end

    test "Spanish is chosen from the path, including the bare /es", %{js: js} do
      assert js =~ ~r/window\.location\.pathname/
      assert js =~ ~r/pathname\s*===\s*"\/es"/
      assert js =~ ~r/pathname\.startsWith\(\s*"\/es\/"\s*\)/
      refute js =~ ~r/indexOf\(\s*"\/es\/"\s*\)/
    end
  end
end
