defmodule TrWeb.PageController do
  use TrWeb, :controller

  alias Tr.Blog

  @locales TrWeb.Locale.locales()

  plug :put_layout,
       false when action in [:rss_feed, :xml_sitemap, :json_sitemap, :llms_txt, :lab_badge]

  # Embeddable "completed track" SVG badge for READMEs and other sites. It is an image served on its
  # own, so it cannot read the site's CSS variables: its colours are the Night palette's tokens
  # (tokens.css, under .dark), turned into hex when this module compiles.
  @badge_night %{
    paper_2: TrWeb.Tokens.hex(:night, "--color-paper-2"),
    paper_3: TrWeb.Tokens.hex(:night, "--color-paper-3"),
    control: TrWeb.Tokens.hex(:night, "--color-control"),
    ink: TrWeb.Tokens.hex(:night, "--color-ink"),
    ink_2: TrWeb.Tokens.hex(:night, "--color-ink-2"),
    accent: TrWeb.Tokens.hex(:night, "--color-accent"),
    accent_ink: TrWeb.Tokens.hex(:night, "--color-accent-ink")
  }

  @doc false
  def badge_palette, do: @badge_night

  def lab_badge(conn, %{"slug" => slug}) do
    slug = String.replace_suffix(slug, ".svg", "")
    track = Enum.find(Tr.Labs.tracks(), &(&1.slug == slug))

    {right, fill, ink} =
      if track,
        do: {"#{track.title} ✓", @badge_night.accent, @badge_night.accent_ink},
        else: {"unknown track", @badge_night.paper_3, @badge_night.ink_2}

    conn
    |> put_resp_content_type("image/svg+xml")
    |> put_resp_header("cache-control", "public, max-age=3600")
    |> send_resp(200, badge_svg("SegFault Labs", right, fill, ink))
  end

  # Widths are estimated for an 11px monospace face, 0.6em per character.
  defp badge_svg(left, right, fill, ink) do
    lw = round(String.length(left) * 6.6) + 20
    rw = round(String.length(right) * 6.6) + 20
    w = lw + rw

    e = fn s ->
      s
      |> String.replace("&", "&amp;")
      |> String.replace("<", "&lt;")
      |> String.replace(">", "&gt;")
    end

    """
    <svg xmlns="http://www.w3.org/2000/svg" width="#{w}" height="20" role="img" aria-label="#{e.(left)}: #{e.(right)}">
      <clipPath id="r"><rect width="#{w}" height="20" rx="10"/></clipPath>
      <g clip-path="url(#r)">
        <rect width="#{lw}" height="20" fill="#{@badge_night.paper_2}"/>
        <rect x="#{lw}" width="#{rw}" height="20" fill="#{fill}"/>
      </g>
      <rect x="0.5" y="0.5" width="#{w - 1}" height="19" rx="9.5" fill="none" stroke="#{@badge_night.control}"/>
      <g font-family="monospace" font-size="11" text-anchor="middle">
        <text x="#{div(lw, 2)}" y="14" fill="#{@badge_night.ink}">#{e.(left)}</text>
        <text x="#{lw + div(rw, 2)}" y="14" fill="#{ink}">#{e.(right)}</text>
      </g>
    </svg>
    """
  end

  def xml_sitemap(conn, _params) do
    en_posts = Blog.posts("en")
    es_posts = Blog.posts("es")

    conn
    |> put_resp_content_type("text/xml")
    |> render("sitemap.xml", en_posts: en_posts, es_posts: es_posts)
  end

  def rss_feed(conn, %{"locale" => locale}) do
    Gettext.put_locale(TrWeb.Gettext, locale)
    posts = Blog.posts(Gettext.get_locale(TrWeb.Gettext))

    conn
    |> put_resp_content_type("text/xml")
    |> render("index.xml", posts: posts)
  end

  def rss_feed(conn, _params) do
    posts = Blog.posts(Gettext.get_locale(TrWeb.Gettext))

    conn
    |> put_resp_content_type("text/xml")
    |> render("index.xml", posts: posts)
  end

  def index(conn, _params) do
    oauth_google_url = ElixirAuthGoogle.generate_oauth_url(conn)
    render(conn, "index.html", oauth_google_url: oauth_google_url)
  end

  def welcome(conn, _params) do
    render(conn, "welcome.html")
  end

  def json_sitemap(conn, %{"locale" => locale}) do
    Gettext.put_locale(TrWeb.Gettext, locale)
    posts = Blog.posts(Gettext.get_locale(TrWeb.Gettext))

    conn
    |> put_resp_content_type("application/feed+json")
    |> json(%{
      version: "https://jsonfeed.org/version/1.1",
      title:
        gettext(
          "Learn about DevOps, Linux, Containers, Kubernetes, CI/CD, AWS, Terraform | SegFault"
        ),
      home_page_url: "https://segfault.pw/",
      feed_url: "https://segfault.pw/index.json",
      description:
        gettext(
          "Learn about DevOps, Linux, Containers, Kubernetes, CI/CD, AWS, Terraform, Docker, and more."
        ),
      favicon: "https://segfault.pw/favicon.ico",
      language: Gettext.get_locale(TrWeb.Gettext),
      items:
        for post <- posts do
          %{
            id: post.id,
            url: url(~p"/#{Gettext.get_locale(TrWeb.Gettext)}/blog/#{post.id}"),
            title: post.title,
            content_html: post.body,
            date_published: post.date |> format_date,
            summary: post.description,
            image: url(~p"/images/#{post.image}"),
            tags: Enum.join(post.tags, ", "),
            language: Gettext.get_locale(TrWeb.Gettext),
            authors: [
              %{
                name: "Gabriel"
              }
            ]
          }
        end
    })
  end

  def json_sitemap(conn, _params) do
    json_sitemap(conn, %{"locale" => "en"})
  end

  # "/:locale" matches any single-segment path, so an unknown one would otherwise get the home page
  # with a 200 (a soft 404). Only the two languages are the home page; any other segment is answered
  # exactly as an unmatched path is (NoRouteError: the 404 page, not re-raised or logged as an error).
  # Path params only: a `?locale=` query on "/" must not turn the home page into a 404.
  def home(%Plug.Conn{path_params: %{"locale" => locale}} = conn, _params)
      when locale not in @locales do
    raise Phoenix.Router.NoRouteError, conn: conn, router: TrWeb.Router
  end

  def home(conn, _params) do
    locale = Gettext.get_locale(TrWeb.Gettext)
    other_locale = if locale == "en", do: "es", else: "en"
    base = TrWeb.Endpoint.url()
    testimonials = Map.get_lazy(conn.assigns, :testimonials, &Tr.Company.testimonials/0)

    conn
    |> assign(:page_title, gettext("SegFault: security-first software, understood in depth"))
    |> assign(
      :og_description,
      gettext(
        "Segfault is an independent software company. We build sreagent, AI-assisted incident investigation, and fretcade, guitar practice that listens."
      )
    )
    |> assign(:og_url, base <> "/" <> locale)
    |> assign(:og_hreflang_en, base <> "/en")
    |> assign(:og_hreflang_es, base <> "/es")
    |> assign(:og_image, url(~p"/images/og-home.png"))
    |> assign(:og_schema, :organization)
    |> assign(:preload_font, ~p"/fonts/instrument-serif-latin-400.woff2")
    |> assign(:products, Tr.Company.products())
    |> assign(:principles, Tr.Company.principles(locale))
    |> assign(:testimonials, testimonials)
    |> assign(:locale, locale)
    |> assign(:other_locale, other_locale)
    |> put_layout(html: {TrWeb.Layouts, :home})
    |> render(:home)
  end

  def privacy(conn, _params) do
    locale = Gettext.get_locale(TrWeb.Gettext)

    conn
    |> assign(:og_url, TrWeb.Endpoint.url() <> "/#{locale}/privacy")
    |> assign(:page_title, "SegFault - Privacy Policy")
    |> assign(:og_hreflang_en, TrWeb.Endpoint.url() <> "/en/privacy")
    |> assign(:og_hreflang_es, TrWeb.Endpoint.url() <> "/es/privacy")
    |> render(:privacy)
  end

  def about(conn, _params) do
    locale = Gettext.get_locale(TrWeb.Gettext)

    conn
    |> assign(:og_url, TrWeb.Endpoint.url() <> "/#{locale}/about")
    |> assign(:page_title, "SegFault - About")
    |> assign(:og_hreflang_en, TrWeb.Endpoint.url() <> "/en/about")
    |> assign(:og_hreflang_es, TrWeb.Endpoint.url() <> "/es/about")
    |> render(:about)
  end

  def tags(conn, _params) do
    locale = Gettext.get_locale(TrWeb.Gettext)

    conn
    |> assign(:og_url, TrWeb.Endpoint.url() <> "/#{locale}/blog/tags")
    |> assign(:page_title, "SegFault - Tags")
    |> assign(:og_hreflang_en, TrWeb.Endpoint.url() <> "/en/blog/tags")
    |> assign(:og_hreflang_es, TrWeb.Endpoint.url() <> "/es/blog/tags")
    |> render(tags: Tr.Blog.all_tags())
  end

  def by_tag(conn, %{"tag" => tag} = _params) do
    locale = Gettext.get_locale(TrWeb.Gettext)

    conn
    |> assign(:og_url, TrWeb.Endpoint.url() <> "/#{locale}/blog/tags/#{tag}")
    |> assign(:page_title, "SegFault - #{tag}")
    |> assign(:og_hreflang_en, TrWeb.Endpoint.url() <> "/en/blog/tags/#{tag}")
    |> assign(:og_hreflang_es, TrWeb.Endpoint.url() <> "/es/blog/tags/#{tag}")
    |> render(posts: Blog.by_tag(Gettext.get_locale(TrWeb.Gettext), tag))
  end

  def llms_txt(conn, _params) do
    en_posts = Blog.posts("en")
    base_url = TrWeb.Endpoint.url()

    # Group posts by series/tag
    devops_posts = Enum.filter(en_posts, &("devops" in &1.tags))
    sre_posts = Enum.filter(en_posts, &("sre" in &1.tags))

    already_listed = devops_posts ++ sre_posts

    kubernetes_posts =
      en_posts
      |> Enum.filter(&("kubernetes" in &1.tags))
      |> Enum.reject(&(&1 in already_listed))

    other_posts = Enum.reject(en_posts, &(&1 in (already_listed ++ kubernetes_posts)))

    products = Gettext.with_locale(TrWeb.Gettext, "en", &Tr.Company.products/0)

    content = """
    # SegFault

    > Segfault is an independent software company. It builds the products listed below and publishes
    > a technical blog by Gabriel Garrido.

    ## Products

    #{render_product_list(products)}

    ## Blog

    The blog covers DevOps, Kubernetes, AWS, Terraform, Docker, CI/CD, SRE, GitHub Actions, Elixir,
    and cloud-native technologies. All articles include practical, hands-on examples with working
    code. Content is bilingual (English and Spanish).

    The blog features two comprehensive series: "DevOps from Zero to Hero" (20 articles from beginner
    to production-ready) and "SRE" (14 articles on advanced site reliability engineering). It also
    includes deep dives on containers, GitOps, security, observability, and infrastructure as code.

    ## DevOps from Zero to Hero Series

    #{render_post_list(devops_posts, base_url)}

    ## SRE Series

    #{render_post_list(sre_posts, base_url)}

    ## Kubernetes and Cloud Native

    #{render_post_list(kubernetes_posts, base_url)}

    ## Optional

    #{render_post_list(other_posts, base_url)}
    """

    conn
    |> put_resp_content_type("text/plain")
    |> send_resp(200, content)
  end

  defp render_product_list(products) do
    Enum.map_join(products, "\n", fn product ->
      "- [#{product.name}](#{product.url}): #{product.description}"
    end)
  end

  defp render_post_list(posts, base_url) do
    Enum.map_join(posts, "\n", fn post ->
      "- [#{post.title}](#{base_url}/en/blog/#{post.id}): #{post.description}"
    end)
  end

  defp format_date(date) do
    date
    |> to_string()
  end
end
