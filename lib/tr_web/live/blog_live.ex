defmodule TrWeb.BlogLive do
  use TrWeb, :live_view
  alias Tr.Blog
  alias TrWeb.PostComponent

  @impl true
  def mount(_params, _session, socket) do
    locale = Gettext.get_locale(TrWeb.Gettext)
    posts = Blog.posts(locale)
    featured_post = Blog.get_latest_post(locale, 1)

    {
      :ok,
      socket
      |> assign(:page_title, "SegFault - Blog")
      |> assign(:og_url, TrWeb.Endpoint.url() <> "/#{locale}/blog")
      |> assign(:og_hreflang_en, TrWeb.Endpoint.url() <> "/en/blog")
      |> assign(:og_hreflang_es, TrWeb.Endpoint.url() <> "/es/blog")
      |> assign(:posts, posts)
      |> assign(:featured_post, featured_post)
      |> assign(:locale, locale)
    }
  end

  @impl true
  def render(assigns) do
    ~H"""
    <div class="lumen-page">
      <header class="lumen-page-head">
        <h1 class="lumen-page-title">{gettext("Blog")}</h1>
        <p class="lumen-page-lede">
          {gettext("DevOps, Linux, Containers, Kubernetes, and cloud technologies.")}
        </p>
        <div class="lumen-actions">
          <.link navigate={~p"/#{@locale}/blog/tags"} class="lumen-btn lumen-btn--quiet">
            {gettext("Tags")}
          </.link>
        </div>
      </header>

      <article
        :if={@featured_post}
        id={@featured_post.id}
        class="lumen-card lumen-feature"
        data-role="featured"
      >
        <p class="lumen-eyebrow">{gettext("Latest post")}</p>
        <h2 class="lumen-feature__title">
          <.link navigate={~p"/#{@locale}/blog/#{@featured_post.id}"}>
            {@featured_post.title}
          </.link>
        </h2>
        <p class="lumen-meta">
          <time datetime={Date.to_iso8601(@featured_post.date)}>{@featured_post.date}</time>
          <span aria-hidden="true">·</span>
          <span>{Tr.Blog.reading_time(@featured_post)} {gettext("min read")}</span>
        </p>
        <p class="lumen-feature__text">{@featured_post.description}</p>
      </article>

      <div id="posts" class="lumen-rows">
        <PostComponent.render_post_card :for={post <- Enum.drop(@posts, 1)} post={post} />
      </div>
    </div>
    """
  end
end
