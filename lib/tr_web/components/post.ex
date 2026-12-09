defmodule TrWeb.PostComponent do
  @moduledoc """
  The pieces the blog's lists are made of: a tag link with its post count, and
  a ruled row per post (date and reading time, title, tags). Rows go inside a
  `lumen-rows` container; the title keeps the post's own capitalisation.
  """
  use TrWeb, :html

  @doc """
  A tag link in a list item. It shows the tag's post count unless `count: false` is given, as the
  post page does for its own tags.
  """
  def render_tag_card(assigns) do
    # Callers pass plain maps, which have no attr defaults, so the flag's default is set here.
    assigns = Map.put_new(assigns, :count, true)

    ~H"""
    <li class="m-0 list-none">
      <.link navigate={~p"/#{locale()}/blog/tags/#{@tag}"} class="lumen-tag">
        {@tag}
        <span :if={@count} class="lumen-meta">{Enum.count(Tr.Blog.by_tag(locale(), @tag))}</span>
      </.link>
    </li>
    """
  end

  def render_post_card(assigns) do
    ~H"""
    <article id={@post.id} class="lumen-row">
      <p class="lumen-meta lumen-row__meta">
        <time datetime={Date.to_iso8601(@post.date)}>{@post.date}</time>
        <span aria-hidden="true">·</span>
        <span>{Tr.Blog.reading_time(@post)} {gettext("min read")}</span>
      </p>
      <h2 class="lumen-row__title">
        <.link navigate={~p"/#{locale()}/blog/#{@post.id}"}>{@post.title}</.link>
      </h2>
      <ul :if={@post.tags != []} class="lumen-row__tags" role="list">
        <li :for={tag <- @post.tags}>
          <.link navigate={~p"/#{locale()}/blog/tags/#{tag}"} class="lumen-tag">{tag}</.link>
        </li>
      </ul>
    </article>
    """
  end

  # Callers pass plain maps (`render_post_card(%{post: post})`) as well as HEEx attributes, so the
  # locale is read here instead of being assigned.
  defp locale, do: Gettext.get_locale(TrWeb.Gettext)
end
