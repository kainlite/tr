defmodule TrWeb.DashboardLive do
  @moduledoc """
  This module is responsible for managing the admin dashboard
  """

  use TrWeb, :live_view

  @impl true
  def mount(%{"comments" => "all"}, _session, socket) do
    if connected?(socket) do
      Phoenix.PubSub.subscribe(Tr.PubSub, "#admin-dashboard")
    end

    {:ok,
     socket
     |> assign(:comments, Tr.Post.list_comments())
     |> assign_dashboard_stats()
     |> assign_cross_post_data()}
  end

  @impl true
  def mount(_, _session, socket) do
    if connected?(socket) do
      Phoenix.PubSub.subscribe(Tr.PubSub, "#admin-dashboard")
    end

    Process.send_after(self(), :refresh, 5000)

    {:ok,
     socket
     |> assign(:comments, Tr.Post.get_unapproved_comments())
     |> assign_dashboard_stats()
     |> assign_cross_post_data()}
  end

  defp assign_dashboard_stats(socket) do
    en_posts = Tr.Blog.posts("en")
    es_posts = Tr.Blog.posts("es")

    avg_reading =
      (fn posts ->
         total = Enum.reduce(posts, 0, fn p, acc -> acc + Tr.Blog.reading_time(p) end)
         div(total, length(posts))
       end).(en_posts)

    socket
    |> assign(:user_stats, TrWeb.Presence.list_connected_users())
    |> assign(:users, Tr.Accounts.get_users(10))
    |> assign(:total_posts_en, length(en_posts))
    |> assign(:total_posts_es, length(es_posts))
    |> assign(:total_tags, length(Tr.Blog.all_tags()))
    |> assign(:avg_reading_time, avg_reading)
    |> assign(:total_reactions, Tr.Post.get_total_reactions_count())
    |> assign(:approved_comments, Tr.Post.get_approved_comments_count())
    |> assign(:pending_comments, Tr.Post.get_unapproved_comments_count())
    |> assign(:subscribers_count, Tr.Accounts.get_subscribers_count())
    |> assign(:top_reacted, Tr.Post.get_top_reacted_posts(5))
    |> assign(:most_commented, Tr.Post.get_most_commented_posts(5))
    |> assign(:unannounced_posts, Tr.Tracker.get_unannounced_posts())
  end

  defp assign_cross_post_data(socket) do
    socket
    |> assign(:cross_post_pending, Tr.CrossPoster.get_all_pending())
    |> assign(:linkedin_configured, Tr.CrossPoster.LinkedIn.configured?())
    |> assign(:substack_configured, Tr.CrossPoster.Substack.draft_api_configured?())
  end

  attr :label, :string, required: true
  attr :value, :any, required: true

  defp stat_card(assigns) do
    ~H"""
    <div class="lumen-card lumen-stat">
      <p class="lumen-eyebrow">{@label}</p>
      <p class="lumen-stat__value">{@value}</p>
    </div>
    """
  end

  attr :title, :string, required: true
  slot :inner_block, required: true

  defp stat_group(assigns) do
    ~H"""
    <section class="lumen-stack">
      <h2 class="lumen-section-title">{@title}</h2>
      <div class="lumen-stats">{render_slot(@inner_block)}</div>
    </section>
    """
  end

  attr :rows, :list, required: true
  attr :empty, :string, required: true

  defp ranked(assigns) do
    ~H"""
    <p :if={@rows == []} class="lumen-hint">{@empty}</p>
    <ol :if={@rows != []} class="lumen-ranks">
      <li :for={{{slug, count}, idx} <- Enum.with_index(@rows, 1)}>
        <span class="lumen-meta">{idx}.</span>
        <.link href={"/en/blog/#{slug}"}>{slug}</.link>
        <span class="lumen-meta">({count})</span>
      </li>
    </ol>
    """
  end

  @impl true
  def render(assigns) do
    ~H"""
    <div class="lumen-page">
      <header class="lumen-page-head">
        <h1 class="lumen-page-title">{gettext("Dashboard")}</h1>
      </header>

      <.stat_group title={gettext("System")}>
        <.stat_card label={gettext("Registered Users")} value={Tr.Accounts.get_users_count()} />
        <.stat_card label={gettext("Connected Users")} value={@user_stats.total} />
        <.stat_card label={gettext("Subscribers")} value={@subscribers_count} />
        <.stat_card label={gettext("Unannounced")} value={length(@unannounced_posts)} />
      </.stat_group>

      <.stat_group title={gettext("Content")}>
        <.stat_card label={gettext("Posts (EN)")} value={@total_posts_en} />
        <.stat_card label={gettext("Posts (ES)")} value={@total_posts_es} />
        <.stat_card label={gettext("Tags")} value={@total_tags} />
        <.stat_card
          label={gettext("Avg Read Time")}
          value={gettext("%{minutes} min", minutes: @avg_reading_time)}
        />
      </.stat_group>

      <.stat_group title={gettext("Engagement")}>
        <.stat_card label={gettext("Total Reactions")} value={@total_reactions} />
        <.stat_card label={gettext("Approved Comments")} value={@approved_comments} />
        <.stat_card label={gettext("Pending Comments")} value={@pending_comments} />
        <.stat_card label={gettext("Total Comments")} value={Tr.Post.get_comments_count()} />
      </.stat_group>

      <section class="lumen-card">
        <h2 class="lumen-section-title">{gettext("Active Rooms")}</h2>
        <%= if Enum.empty?(@user_stats.per_room) do %>
          <p class="lumen-hint">{gettext("No active rooms")}</p>
        <% else %>
          <ul class="lumen-ranks">
            <%= for {room, count} <- @user_stats.per_room do %>
              <li>
                <.link href={"/en/blog/#{room}"}>{room}</.link>
                <span class="lumen-meta">({gettext("%{count} users", count: count)})</span>
              </li>
            <% end %>
          </ul>
        <% end %>
      </section>

      <div class="lumen-split lumen-split--even">
        <section class="lumen-card">
          <h2 class="lumen-section-title">{gettext("Most Reacted")}</h2>
          <.ranked rows={@top_reacted} empty={gettext("No reactions yet")} />
        </section>

        <section class="lumen-card">
          <h2 class="lumen-section-title">{gettext("Most Commented")}</h2>
          <.ranked rows={@most_commented} empty={gettext("No comments yet")} />
        </section>
      </div>

      <section class="lumen-card">
        <h2 class="lumen-section-title">{gettext("Moderation")}</h2>
        <div class="lumen-actions">
          <.link href={~p"/admin/dashboard?comments=all"} class="lumen-btn lumen-btn--quiet">
            {gettext("all")}
          </.link>
          <.link
            href={~p"/admin/dashboard?comments=unapproved"}
            class="lumen-btn lumen-btn--quiet"
          >
            {gettext("unapproved")}
          </.link>
        </div>

        <.table id="comments" rows={@comments}>
          <:col :let={comment} label={gettext("id")}>{comment.id}</:col>
          <:col :let={comment} label={gettext("slug")}>
            <.link href={"/en/blog/#{comment.slug}"}>{comment.slug}</.link>
          </:col>
          <:col :let={comment} label={gettext("email")}>{comment.user.email}</:col>
          <:col :let={comment} label={gettext("body")}>{comment.body}</:col>
          <:col :let={comment} label={gettext("actions")}>
            <div class="lumen-actions">
              <.link
                class="lumen-btn lumen-btn--quiet"
                phx-click="approve_comment"
                phx-value-slug={comment.slug}
                phx-value-comment-id={comment.id}
                data-confirm={gettext("Are you sure?")}
              >
                {gettext("approve")}
              </.link>
              <.link
                class="lumen-btn lumen-btn--danger"
                phx-click="delete_comment"
                phx-value-slug={comment.slug}
                phx-value-comment-id={comment.id}
                data-confirm={gettext("Are you sure?")}
              >
                {gettext("delete")}
              </.link>
            </div>
          </:col>
        </.table>
      </section>

      <section class="lumen-card">
        <h2 class="lumen-section-title">{gettext("Recent Users")}</h2>
        <.table id="users" rows={@users}>
          <:col :let={user} label={gettext("id")}>{user.id}</:col>
          <:col :let={user} label={gettext("email")}>{user.email}</:col>
          <:col :let={user} label={gettext("github")}>{user.github_username}</:col>
          <:col :let={user} label={gettext("name")}>{user.display_name}</:col>
          <:col :let={user} label={gettext("confirmed")}>
            <span :if={user.confirmed_at} class="lumen-status lumen-status--success">
              {gettext("yes")}
            </span>
            <span :if={!user.confirmed_at} class="lumen-status lumen-status--danger">
              {gettext("no")}
            </span>
          </:col>
          <:col :let={user} label={gettext("subscribed")}>
            <span :if={user.accept_emails} class="lumen-status lumen-status--success">
              {gettext("yes")}
            </span>
            <span :if={!user.accept_emails} class="lumen-status lumen-status--danger">
              {gettext("no")}
            </span>
          </:col>
        </.table>
      </section>

      <section class="lumen-card">
        <h2 class="lumen-section-title">{gettext("Cross-Posting")}</h2>
        <p :if={!@linkedin_configured} class="lumen-status lumen-status--warning">
          {gettext("LinkedIn not configured (set LINKEDIN_ACCESS_TOKEN and LINKEDIN_PERSON_URN)")}
        </p>
        <.table id="cross-posts" rows={@cross_post_pending}>
          <:col :let={tracker} label={gettext("Slug")}>
            <.link href={"/en/blog/#{tracker.slug}"}>{tracker.slug}</.link>
          </:col>
          <:col :let={tracker} label="LinkedIn">
            <div class="lumen-actions">
              <span :if={tracker.linkedin_posted} class="lumen-status lumen-status--success">
                {gettext("posted")}
              </span>
              <button
                :if={!tracker.linkedin_posted}
                phx-click="linkedin_post"
                phx-value-slug={tracker.slug}
                disabled={!@linkedin_configured}
                class="lumen-btn lumen-btn--quiet"
                data-confirm={gettext("Post to LinkedIn?")}
              >
                {pgettext("dashboard action", "post")}
              </button>
              <button
                id={"copy-li-" <> tracker.slug}
                phx-hook="CopyHtml"
                phx-click="linkedin_content"
                phx-value-slug={tracker.slug}
                class="lumen-btn lumen-btn--quiet"
              >
                {gettext("copy")}
              </button>
            </div>
          </:col>
          <:col :let={tracker} label="Substack">
            <span :if={tracker.substack_drafted} class="lumen-status lumen-status--success">
              {gettext("drafted")}
            </span>
            <div :if={!tracker.substack_drafted} class="lumen-actions">
              <button
                phx-click="substack_draft"
                phx-value-slug={tracker.slug}
                disabled={!@substack_configured}
                class="lumen-btn lumen-btn--quiet"
                data-confirm={gettext("Push draft to Substack?")}
              >
                {gettext("draft")}
              </button>
              <button
                id={"copy-html-" <> tracker.slug}
                phx-hook="CopyHtml"
                phx-click="substack_content"
                phx-value-slug={tracker.slug}
                class="lumen-btn lumen-btn--quiet"
              >
                {gettext("copy")}
              </button>
            </div>
          </:col>
        </.table>
      </section>
    </div>
    """
  end

  @impl true
  def handle_event("approve_comment", params, socket) do
    comment_id = Map.get(params, "comment-id")
    comment = Tr.Post.get_comment(comment_id)

    broadcast(Tr.Post.approve_comment(comment))
    {:noreply, socket |> put_flash(:info, gettext("Comment approved successfully."))}
  end

  @impl true
  def handle_event("delete_comment", params, socket) do
    comment_id = Map.get(params, "comment-id")
    comment = Tr.Post.get_comment(comment_id)
    broadcast(Tr.Post.delete_comment(comment))

    {:noreply, socket |> put_flash(:info, gettext("Comment deleted successfully."))}
  end

  @impl true
  def handle_event("linkedin_post", %{"slug" => slug}, socket) do
    case Tr.CrossPoster.LinkedIn.share_post(slug) do
      {:ok, post_id} ->
        tracker = Tr.CrossPoster.get_by_slug(slug)

        Tr.CrossPoster.update_tracker(tracker, %{
          linkedin_posted: true,
          linkedin_post_id: post_id,
          linkedin_posted_at: DateTime.utc_now() |> DateTime.truncate(:second)
        })

        {:noreply,
         socket
         |> put_flash(:info, gettext("Posted to LinkedIn successfully."))
         |> assign(:cross_post_pending, Tr.CrossPoster.get_all_pending())}

      {:error, reason} ->
        {:noreply,
         socket
         |> put_flash(:error, gettext("LinkedIn post failed: %{reason}", reason: inspect(reason)))}
    end
  end

  @impl true
  def handle_event("substack_draft", %{"slug" => slug}, socket) do
    case Tr.CrossPoster.Substack.create_draft(slug) do
      {:ok, draft_url} ->
        tracker = Tr.CrossPoster.get_by_slug(slug)

        Tr.CrossPoster.update_tracker(tracker, %{
          substack_drafted: true,
          substack_post_url: draft_url,
          substack_drafted_at: DateTime.utc_now() |> DateTime.truncate(:second)
        })

        {:noreply,
         socket
         |> put_flash(:info, gettext("Substack draft created successfully."))
         |> assign(:cross_post_pending, Tr.CrossPoster.get_all_pending())}

      {:error, reason} ->
        {:noreply,
         socket
         |> put_flash(
           :error,
           gettext("Substack draft failed: %{reason}", reason: inspect(reason))
         )}
    end
  end

  @impl true
  def handle_event("substack_content", %{"slug" => slug}, socket) do
    case Tr.CrossPoster.Substack.generate_content(slug) do
      {:ok, content} ->
        {:noreply,
         push_event(socket, "copy_to_clipboard", %{
           text: content.body_html,
           target: "copy-html-" <> slug
         })}

      {:error, reason} ->
        {:noreply,
         socket
         |> put_flash(
           :error,
           gettext("Failed to generate content: %{reason}", reason: inspect(reason))
         )}
    end
  end

  @impl true
  def handle_event("linkedin_content", %{"slug" => slug}, socket) do
    case Tr.CrossPoster.LinkedIn.generate_content(slug) do
      {:ok, content} ->
        {:noreply,
         push_event(socket, "copy_to_clipboard", %{
           text: content.body_html,
           target: "copy-li-" <> slug
         })}

      {:error, reason} ->
        {:noreply,
         socket
         |> put_flash(
           :error,
           gettext("Failed to generate content: %{reason}", reason: inspect(reason))
         )}
    end
  end

  @impl true
  def handle_info(:refresh, socket) do
    Process.send_after(self(), :refresh, 5000)

    {:noreply,
     socket
     |> assign(:comments, Tr.Post.get_unapproved_comments())
     |> assign_dashboard_stats()
     |> assign(:cross_post_pending, Tr.CrossPoster.get_all_pending())}
  end

  @impl true
  def handle_info(comment, socket) do
    comments =
      Enum.filter(socket.assigns.comments, fn item ->
        item.id != comment.id
      end)

    {:noreply, assign(socket, :comments, comments)}
  end

  defp broadcast({:ok, message}) do
    Phoenix.PubSub.broadcast(Tr.PubSub, "#admin-dashboard", message)

    {:ok, message}
  end
end
