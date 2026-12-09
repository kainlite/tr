defmodule TrWeb.CommentComponent do
  @moduledoc """
  Comment dumb component
  """
  use TrWeb, :html

  def render_comment(assigns) do
    ~H"""
    <% body =
      if @comment.approved, do: @comment.body, else: gettext("Comment hidden, awaiting moderation...") %>
    <article class={["lumen-comment", @classes]}>
      <img class="lumen-comment__avatar" src={@avatar_url} alt="" width="40" height="40" />
      <div class="lumen-comment__main">
        <p class="lumen-comment__head">
          <span class="lumen-comment__name">@{@display_name}</span>
          <time class="lumen-meta" datetime={to_string(@comment.updated_at)}>
            {@comment.updated_at}
          </time>
        </p>
        <p class={[
          "lumen-comment__body line-clamp-3",
          !@comment.approved && "lumen-comment__body--held"
        ]}>
          {body}
        </p>
        <.link
          id={@link_id}
          phx-hook="Scroll"
          class="lumen-comment__action"
          phx-click="prepare_comment_form"
          phx-value-slug={@comment.slug}
          phx-value-comment-id={@comment.id}
        >
          {gettext("Reply")}
        </.link>
      </div>
    </article>
    """
  end

  def render_comment_input(assigns) do
    ~H"""
    <div class="lumen-comment-form">
      <p :if={!is_nil(@parent_comment_id)} class="lumen-comment-form__reply">
        <span>
          {gettext("Replying in thread #%{id} as %{name}",
            id: @parent_comment_id,
            name: @display_name
          )}
        </span>
        <.link class="lumen-comment__action" phx-click="clear_comment_form">
          {gettext("Clear")}
        </.link>
      </p>
      <p class="lumen-meta lumen-comment-form__as">@{@display_name}</p>
      <.simple_form for={@form} id="comment_form" phx-submit="save">
        <.error :if={@check_errors}>
          {gettext("Oops, something went wrong! Please check the errors below.")}
        </.error>
        <.input field={@form[:body]} type="textarea" label={gettext("Message")} required />
        <input
          type="hidden"
          name={@form[:parent_comment_id].name}
          id="hidden_parent_comment_id"
          value={@parent_comment_id}
        />
        <input type="hidden" name={@form[:slug].name} id="hidden_post_slug" value={@post.id} />
        <:actions>
          <.button id="comment_submit" phx-disable-with={gettext("Saving...")}>
            {gettext("Send")}
          </.button>
        </:actions>
      </.simple_form>
    </div>
    """
  end
end
