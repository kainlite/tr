defmodule TrWeb.SearchLive do
  use TrWeb, :live_view

  @max_length 120

  @impl true
  def mount(_params, _session, socket) do
    locale = Gettext.get_locale(TrWeb.Gettext)

    {:ok,
     socket
     |> assign(:page_title, "SegFault - Search")
     |> assign(:og_url, TrWeb.Endpoint.url() <> "/#{locale}/blog/search")
     |> assign(:max_length, @max_length)
     |> assign(:q, nil)
     |> assign(:posts, [])}
  end

  @impl true
  def render(assigns) do
    ~H"""
    <div class="lumen-page">
      <header class="lumen-page-head">
        <h1 class="lumen-page-title">{gettext("Search")}</h1>
      </header>

      <.form
        :let={f}
        for={%{}}
        as={:search}
        phx-change="search"
        phx-submit="search"
        id="search_form"
        class="lumen-field max-w-2xl"
      >
        <label class="lumen-label" for={f[:q].id}>{gettext("Search posts")}</label>
        <input
          type="text"
          name={f[:q].name}
          id={f[:q].id}
          value={@q}
          placeholder={gettext("Try full terms like: linux, kubernetes, elixir...")}
          class="lumen-input"
          autocomplete="off"
          autofocus="true"
          maxlength={@max_length}
          phx-debounce="300"
        />
      </.form>

      <div aria-live="polite">
        <div :if={@posts != []} id="search-results" class="lumen-rows">
          <TrWeb.PostComponent.render_post_card :for={post <- @posts} post={post} />
        </div>
        <p :if={@posts == [] && present?(@q)} class="lumen-empty" data-role="empty">
          {gettext("No posts match \"%{query}\".", query: String.trim(@q))}
        </p>
      </div>
    </div>
    """
  end

  @impl true
  def handle_event("search", %{"search" => %{"q" => q}}, socket) when is_binary(q) do
    # maxlength only binds the browser; a longer term from any other client is cut here.
    q = String.slice(q, 0, @max_length)

    posts =
      try do
        q
        |> Tr.Search.search()
        |> Enum.map(& &1.ref)
        |> Tr.Blog.take()
      rescue
        Haystack.Storage.NotFoundError -> []
      end

    {:noreply, assign(socket, q: q, posts: posts)}
  end

  defp present?(nil), do: false
  defp present?(q), do: String.trim(q) != ""
end
