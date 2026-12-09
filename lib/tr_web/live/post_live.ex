defmodule TrWeb.PostLive do
  use TrWeb, :live_view

  alias Tr.Blog
  alias Tr.Post
  alias TrWeb.CommentComponent
  alias TrWeb.Presence

  @topic "users:connected"

  @impl true
  def mount(params, _session, socket) do
    changeset = Tr.Post.change_comment(%Tr.Post.Comment{})
    post_id = Map.get(params, "id")

    if connected?(socket) do
      # Comments PubSub
      Post.subscribe(post_id)

      # Presence PubSub
      Phoenix.PubSub.subscribe(Tr.PubSub, post_id)

      # Track browser session
      {:ok, _} =
        Presence.track(self(), post_id, @topic, %{})
    end

    connected_users = calculate_connected_users(post_id)

    post = Blog.get_post_by_id!(Gettext.get_locale(TrWeb.Gettext), post_id)

    socket =
      socket
      |> assign(:page_title, post.title)
      |> assign(:og_description, post.description)
      |> assign(
        :og_image,
        TrWeb.Endpoint.url() <> "/images/" <> post.image
      )
      |> assign(
        :og_url,
        TrWeb.Endpoint.url() <>
          "/#{Gettext.get_locale(TrWeb.Gettext)}/blog/#{post.id}"
      )
      |> assign(:og_type, "article")
      |> assign(:og_tags, post.tags)
      |> assign(:og_date_published, Date.to_iso8601(post.date))
      |> assign(:og_date_modified, if(post.updated, do: to_string(post.updated)))
      |> assign(:og_hreflang_en, TrWeb.Endpoint.url() <> "/en/blog/#{post.id}")
      |> assign(:og_hreflang_es, TrWeb.Endpoint.url() <> "/es/blog/#{post.id}")
      |> assign(:reading_time, Blog.reading_time(post))
      |> assign(
        :related_posts,
        Blog.related_posts(post, Gettext.get_locale(TrWeb.Gettext))
      )
      |> assign(:params, params)
      |> assign(:post, post)
      |> assign(check_errors: false)
      |> assign_form(changeset)
      |> assign(:comments, Tr.Post.get_parent_comments_for_post(post_id))
      |> assign(:children, Tr.Post.get_children_comments_for_post(post_id))
      |> assign(:parent_comment_id, nil)
      |> assign(:connected_users, connected_users)
      |> assign(:diff, nil)
      |> assign(:reactions, Tr.Post.get_reactions(post_id))
      |> assign(
        :rocket_launch,
        get_styled_reaction(post.id, "rocket-launch", socket.assigns.current_user)
      )
      |> assign(
        :hand_thumb_up,
        get_styled_reaction(post.id, "hand-thumb-up", socket.assigns.current_user)
      )
      |> assign(
        :heart,
        get_styled_reaction(post.id, "heart", socket.assigns.current_user)
      )

    {:ok, socket, temporary_assigns: [form: nil]}
  end

  @impl true
  def render(assigns) do
    ~H"""
    <div class="lumen-progress" aria-hidden="true"><span data-role="bar"></span></div>
    <article id="post-article" phx-hook="ReadingProgress" class="lumen-post">
      <div class="lumen-post__layout">
        <header class="lumen-post__head">
          <ul :if={@post.tags != []} class="lumen-tags" role="list" aria-label={gettext("Tags")}>
            <%= for tag <- @post.tags do %>
              {TrWeb.PostComponent.render_tag_card(%{tag: tag, count: false})}
            <% end %>
          </ul>
          <h1 class="lumen-post__title">{@post.title}</h1>
          <p class="lumen-meta lumen-post__meta">
            <time datetime={Date.to_iso8601(@post.date)}>{@post.date}</time>
            <span aria-hidden="true">·</span>
            <span>{@reading_time} {gettext("min read")}</span>
            <span aria-hidden="true">·</span>
            <span>{@post.author}</span>
            <span :if={@post.updated}>
              <span aria-hidden="true">·</span> {gettext("updated")} {@post.updated}
            </span>
          </p>
          <% post_labs = Tr.Labs.labs_in_post(@post.id) %>
          <a
            :if={post_labs != []}
            href={"#" <> hd(post_labs).div_id}
            class="lumen-btn lumen-btn--quiet"
          >
            <.icon name="hero-beaker" class="w-4 h-4" />
            <span>
              {length(post_labs)} {if length(post_labs) > 1,
                do: gettext("interactive labs"),
                else: gettext("interactive lab")} ↓
            </span>
          </a>
          <figure
            :if={show_hero?(@post.image)}
            class={[
              "lumen-post__hero",
              TrWeb.HeroImage.transparent?(@post.image) && "lumen-post__hero--plate"
            ]}
          >
            <img
              src={~p"/images/#{@post.image}"}
              alt=""
              width="1200"
              height="630"
              decoding="async"
              fetchpriority="high"
            />
          </figure>
        </header>

        <div class="lumen-post__bar">
          <div class="lumen-post__reactions">
            <.link
              phx-click="react"
              phx-value-value="rocket-launch"
              phx-value-slug={@post.id}
              aria-label="awesome"
              id="hero-rocket-launch-link"
              class={reaction_class(@rocket_launch)}
            >
              <.icon name={@rocket_launch} class="w-5 h-5" />
              <span>{Map.get(@reactions, "rocket-launch", 0)}</span>
            </.link>
            <.link
              phx-click="react"
              phx-value-value="heart"
              phx-value-slug={@post.id}
              aria-label="love it"
              id="hero-heart-link"
              class={reaction_class(@heart)}
            >
              <.icon name={@heart} class="w-5 h-5" />
              <span>{Map.get(@reactions, "heart", 0)}</span>
            </.link>
            <.link
              phx-click="react"
              phx-value-value="hand-thumb-up"
              phx-value-slug={@post.id}
              aria-label="like it"
              id="hero-hand-thumb-up-link"
              class={reaction_class(@hand_thumb_up)}
            >
              <.icon name={@hand_thumb_up} class="w-5 h-5" />
              <span>{Map.get(@reactions, "hand-thumb-up", 0)}</span>
            </.link>
          </div>

          <div class="lumen-share">
            <span class="lumen-meta">{gettext("Share")}</span>
            <a
              href={"https://twitter.com/intent/tweet?url=#{URI.encode_www_form(@og_url)}&text=#{URI.encode_www_form(@post.title)}"}
              target="_blank"
              rel="noopener noreferrer"
              aria-label="Share on Twitter"
            >
              <svg class="w-4 h-4" fill="currentColor" viewBox="0 0 24 24" aria-hidden="true">
                <path d="M18.244 2.25h3.308l-7.227 8.26 8.502 11.24H16.17l-5.214-6.817L4.99 21.75H1.68l7.73-8.835L1.254 2.25H8.08l4.713 6.231zm-1.161 17.52h1.833L7.084 4.126H5.117z" />
              </svg>
            </a>
            <a
              href={"https://www.linkedin.com/sharing/share-offsite/?url=#{URI.encode_www_form(@og_url)}"}
              target="_blank"
              rel="noopener noreferrer"
              aria-label="Share on LinkedIn"
            >
              <svg class="w-4 h-4" fill="currentColor" viewBox="0 0 24 24" aria-hidden="true">
                <path d="M20.447 20.452h-3.554v-5.569c0-1.328-.027-3.037-1.852-3.037-1.853 0-2.136 1.445-2.136 2.939v5.667H9.351V9h3.414v1.561h.046c.477-.9 1.637-1.85 3.37-1.85 3.601 0 4.267 2.37 4.267 5.455v6.286zM5.337 7.433c-1.144 0-2.063-.926-2.063-2.065 0-1.138.92-2.063 2.063-2.063 1.14 0 2.064.925 2.064 2.063 0 1.139-.925 2.065-2.064 2.065zm1.782 13.019H3.555V9h3.564v11.452zM22.225 0H1.771C.792 0 0 .774 0 1.729v20.542C0 23.227.792 24 1.771 24h20.451C23.2 24 24 23.227 24 22.271V1.729C24 .774 23.2 0 22.222 0h.003z" />
              </svg>
            </a>
            <a
              href={"https://news.ycombinator.com/submitlink?u=#{URI.encode_www_form(@og_url)}&t=#{URI.encode_www_form(@post.title)}"}
              target="_blank"
              rel="noopener noreferrer"
              aria-label="Share on Hacker News"
            >
              <svg class="w-4 h-4" fill="currentColor" viewBox="0 0 24 24" aria-hidden="true">
                <path d="M0 0v24h24V0H0zm12.8 13.7V19h-1.6v-5.3L7.3 5h1.8l3 6.3L15 5h1.7l-3.9 8.7z" />
              </svg>
            </a>
          </div>
        </div>

        <pre class="hidden" phx-hook="CopyToClipboard" id="hidden-code-block">
          <code class="hidden">
          </code>
        </pre>

        <.toc entries={@post.toc} variant={:inline} />
        <.toc entries={@post.toc} variant={:rail} />

        <.post_body post={@post} current_user={@current_user} />
      </div>

      <div class="lumen-post__after">
        <section class="lumen-post__section" aria-labelledby="post-comments-title">
          <div class="lumen-post__section-head">
            <h2 id="post-comments-title" class="lumen-post__section-title">
              {gettext("Comments")}
            </h2>
            <span class="lumen-meta lumen-online">
              <span class="lumen-online__dot" aria-hidden="true"></span>
              {gettext("Online")}: {@connected_users}
            </span>
          </div>

          <div :if={@comments != []} class="lumen-comments">
            <%= for comment <- @comments do %>
              <% user = Tr.Repo.preload(comment, :user).user %>
              <% link_id = "comment-#{comment.id}-#{:rand.uniform(100_000)}" %>
              <CommentComponent.render_comment
                avatar_url={user.avatar_url}
                display_name={get_display_name(user)}
                comment={comment}
                link_id={link_id}
                classes=""
                approved={comment.approved}
              />

              <%= for child <- Map.get(@children, comment.id, []) do %>
                <% user = Tr.Repo.preload(child, :user).user %>
                <% link_id = "child-comment-#{comment.id}-#{:rand.uniform(100_000)}" %>
                <CommentComponent.render_comment
                  avatar_url={user.avatar_url}
                  display_name={get_display_name(user)}
                  comment={child}
                  link_id={link_id}
                  classes="lumen-comment--reply"
                  approved={child.approved}
                />
              <% end %>
            <% end %>
          </div>

          <%= if @current_user && @current_user.confirmed_at do %>
            <CommentComponent.render_comment_input
              form={@form}
              parent_comment_id={@parent_comment_id}
              display_name={get_display_name(@current_user)}
              post={@post}
              check_errors={@check_errors}
            />
          <% else %>
            <p class="lumen-post__signin">
              {gettext("Please sign in to be able to write comments.")}
            </p>
          <% end %>
        </section>

        <p class="lumen-meta lumen-post__sign">
          <time datetime={Date.to_iso8601(@post.date)}>{@post.date}</time>
          <span aria-hidden="true">·</span>
          <span>{@post.author}</span>
        </p>

        <section
          :if={@related_posts != []}
          class="lumen-post__section"
          aria-labelledby="post-related-title"
        >
          <h2 id="post-related-title" class="lumen-post__section-title">
            {gettext("Related Posts")}
          </h2>
          <div class="lumen-rows">
            <article :for={rp <- @related_posts} class="lumen-row">
              <p class="lumen-meta lumen-row__meta">
                <time datetime={Date.to_iso8601(rp.date)}>{rp.date}</time>
              </p>
              <h3 class="lumen-row__title">
                <.link navigate={~p"/#{Gettext.get_locale(TrWeb.Gettext)}/blog/#{rp.id}"}>
                  {rp.title}
                </.link>
              </h3>
            </article>
          </div>
        </section>
      </div>
    </article>
    """
  end

  @doc """
  The post's table of contents: a sticky rail beside the article on wide
  screens, a collapsed "On this page" list above it on narrow ones. The two
  are never visible together. Every link carries `data-toc-id`, which the
  `ReadingProgress` hook uses to mark the section being read. A post without
  headings renders neither.
  """
  attr :entries, :list, required: true
  attr :variant, :atom, values: [:rail, :inline], required: true

  def toc(%{entries: []} = assigns), do: ~H""

  def toc(%{variant: :rail} = assigns) do
    ~H"""
    <aside class="lumen-post__rail">
      <nav class="lumen-toc" aria-label={gettext("On this page")} data-toc="rail">
        <p class="lumen-eyebrow">{gettext("On this page")}</p>
        <.toc_list entries={@entries} />
      </nav>
    </aside>
    """
  end

  def toc(%{variant: :inline} = assigns) do
    ~H"""
    <details class="lumen-toc-inline">
      <summary class="lumen-toc-inline__summary">{gettext("On this page")}</summary>
      <nav aria-label={gettext("On this page")} data-toc="inline">
        <.toc_list entries={@entries} />
      </nav>
    </details>
    """
  end

  attr :entries, :list, required: true

  defp toc_list(assigns) do
    ~H"""
    <ol class="lumen-toc__list">
      <li :for={h <- @entries} class={"lumen-toc__item lumen-toc__item--i#{h.indent}"}>
        <a href={"#" <> h.id} data-toc-id={h.id} class="lumen-toc__link">{h.text}</a>
      </li>
    </ol>
    """
  end

  @doc """
  The article body. A post flagged `sponsored: true` shows its public part and a
  link to the sponsor's page; a signed-in GitHub sponsor also gets the post's
  encrypted video and the encrypted text in `priv/encrypted/<locale>/<slug>.md`.
  No post is flagged at the moment, so every reader gets the whole body, and
  flagging one again brings the gate back without a code change.
  """
  attr :post, :map, required: true
  attr :current_user, :any, default: nil

  def post_body(assigns) do
    ~H"""
    <div class="lumen-post__body">
      <%= cond do %>
        <% @post.sponsored && @current_user && Tr.SponsorsCache.sponsor?(@current_user.github_username) -> %>
          <div class="lumen-prose">
            {raw(@post.body)}
            <p>
              <iframe
                width="100%"
                height="800px"
                src={decrypt(@post.video)}
                title=""
                frameBorder="0"
                allow="accelerometer; autoplay; clipboard-write; encrypted-media; gyroscope; picture-in-picture; web-share"
                allowFullScreen
              ></iframe>
            </p>
            {@post.id
            |> decrypt_by_path()
            |> Earmark.as_html!()
            |> raw}
          </div>
        <% @post.sponsored && @current_user && !Tr.SponsorsCache.sponsor?(@current_user.github_username) -> %>
          <div class="lumen-prose">{raw(@post.body)}</div>
          {render_sponsor_gate(assigns)}
        <% @post.sponsored && is_nil(@current_user) -> %>
          <div class="lumen-prose">{raw(@post.body)}</div>
          {render_sponsor_gate(assigns)}
        <% true -> %>
          <div class="lumen-prose">{raw(@post.body)}</div>
      <% end %>
    </div>
    """
  end

  @impl true
  def handle_event("react", %{"value" => value, "slug" => slug} = params, socket) do
    if is_nil(socket.assigns.current_user) do
      {:noreply, socket |> put_flash(:error, gettext("You need to be logged in to react."))}
    else
      # Client params first so the server-set user_id wins and cannot be spoofed.
      params = Map.merge(params, %{"user_id" => socket.assigns.current_user.id})

      case Tr.Post.reaction_exists?(slug, value, socket.assigns.current_user.id) do
        true ->
          # credo:disable-for-next-line Credo.Check.Refactor.Nesting
          reaction = Tr.Post.get_reaction(slug, value, socket.assigns.current_user.id)

          case Tr.Post.delete_reaction(reaction) do
            {:ok, _} ->
              {:noreply, socket}

            {:error, _} ->
              {:noreply,
               socket
               |> put_flash(:error, gettext("There is been an error removing your reaction."))}
          end

        false ->
          # credo:disable-for-next-line Credo.Check.Refactor.Nesting
          case Tr.Post.create_reaction(params) do
            {:ok, _} ->
              {:noreply, socket}

            {:error, _} ->
              {:noreply,
               socket
               |> put_flash(:error, gettext("There is been an error saving your reaction."))}
          end
      end
    end
  end

  @impl true
  def handle_event("save", %{"comment" => comment_params}, socket) do
    current_user = socket.assigns.current_user

    # Server-set values must win over client input: merging client params first
    # means user_id (and the removal of :approved from the changeset cast) cannot
    # be spoofed to post as another user or self-approve past moderation.
    params = Map.merge(comment_params, %{"user_id" => current_user.id})

    if is_nil(current_user.confirmed_at) do
      {:noreply, socket |> put_flash(:error, gettext("You need to validate your account"))}
    else
      case Tr.Post.create_comment(params) do
        {:ok, comment} ->
          # credo:disable-for-next-line Credo.Check.Refactor.Nesting
          if !is_nil(comment.parent_comment_id) &&
               Tr.Post.get_comment(comment.parent_comment_id).user_id != current_user.id do
            Tr.PostTracker.Notifier.deliver_new_reply_notification(
              Tr.Accounts.get_user!(Tr.Post.get_comment(comment.parent_comment_id).user_id),
              comment.body,
              "#{TrWeb.Endpoint.url()}/#{Gettext.get_locale(TrWeb.Gettext)}/blog/#{comment.slug}"
            )
          end

          # credo:disable-for-next-line Credo.Check.Refactor.Nesting
          if is_nil(comment.parent_comment_id) do
            Tr.PostTracker.Notifier.deliver_new_comment_notification(
              Tr.Accounts.get_admin_user(),
              comment.body,
              "#{TrWeb.Endpoint.url()}/#{Gettext.get_locale(TrWeb.Gettext)}/blog/#{comment.slug}"
            )
          end

          {:noreply,
           socket
           |> assign_form(Tr.Post.change_comment(%Tr.Post.Comment{}))
           |> put_flash(:info, gettext("Comment saved successfully."))}

        {:error, %Ecto.Changeset{} = changeset} ->
          {:noreply,
           socket
           |> assign(check_errors: true)
           |> assign_form(changeset)
           |> put_flash(:error, gettext("There is been an error saving your comment."))}
      end
    end
  end

  @impl true
  def handle_event(
        "prepare_comment_form",
        %{"slug" => _, "comment-id" => parent_comment_id},
        socket
      ) do
    comment = Tr.Post.get_comment(parent_comment_id)

    parent_comment_id =
      if comment.parent_comment_id, do: comment.parent_comment_id, else: comment.id

    {:noreply, assign(socket, :parent_comment_id, parent_comment_id)}
  end

  @impl true
  def handle_event(
        "clear_comment_form",
        _,
        socket
      ) do
    {:noreply, assign(socket, :parent_comment_id, nil)}
  end

  @impl true
  def handle_info({:reaction_created, reaction}, socket) do
    {:noreply,
     socket
     |> assign(:reactions, Tr.Post.get_reactions(reaction.slug))
     |> assign(
       :rocket_launch,
       get_styled_reaction(reaction.slug, "rocket-launch", socket.assigns.current_user)
     )
     |> assign(
       :hand_thumb_up,
       get_styled_reaction(reaction.slug, "hand-thumb-up", socket.assigns.current_user)
     )
     |> assign(:heart, get_styled_reaction(reaction.slug, "heart", socket.assigns.current_user))}
  end

  @impl true
  def handle_info({:reaction_deleted, reaction}, socket) do
    {:noreply,
     socket
     |> assign(:reactions, Tr.Post.get_reactions(reaction.slug))
     |> assign(
       :rocket_launch,
       get_styled_reaction(reaction.slug, "rocket-launch", socket.assigns.current_user)
     )
     |> assign(
       :hand_thumb_up,
       get_styled_reaction(reaction.slug, "hand-thumb-up", socket.assigns.current_user)
     )
     |> assign(:heart, get_styled_reaction(reaction.slug, "heart", socket.assigns.current_user))}
  end

  @impl true
  def handle_info({:comment_created, comment}, socket) do
    comments =
      if is_nil(comment.parent_comment_id) do
        socket.assigns.comments ++ [comment]
      else
        socket.assigns.comments
      end

    children =
      if is_nil(comment.parent_comment_id) do
        socket.assigns.children
      else
        Map.put(
          socket.assigns.children,
          comment.parent_comment_id,
          Map.get(socket.assigns.children, comment.parent_comment_id, []) ++ [comment]
        )
      end

    {:noreply,
     socket
     |> assign(:comments, comments)
     |> assign(:children, children)}
  end

  @impl true
  def handle_info(
        %{
          topic: topic,
          event: "presence_diff",
          payload: %{joins: _joins, leaves: _leaves}
        },
        socket
      ) do
    {:noreply, socket |> assign(:connected_users, calculate_connected_users(topic))}
  end

  @impl true
  def handle_info({:email, _}, socket) do
    {:noreply, socket}
  end

  defp calculate_connected_users(post_id) do
    connected_users = Map.get(Presence.list(post_id), @topic, %{})
    metas = Map.get(connected_users, :metas, [])
    Enum.count(metas)
  end

  defp assign_form(socket, %Ecto.Changeset{} = changeset) do
    form = to_form(changeset, as: "comment")

    if changeset.valid? do
      assign(socket, form: form, check_errors: false)
    else
      assign(socket, form: form)
    end
  end

  defp get_display_name(user) do
    if user && !is_nil(user.display_name) do
      user.display_name
    else
      Tr.Faker.display_name()
    end
  end

  defp get_styled_reaction(_, value, current_user) when is_nil(current_user) do
    "hero-#{value}"
  end

  defp get_styled_reaction(post_id, value, current_user) when not is_nil(current_user) do
    reaction = Tr.Post.reaction_exists?(post_id, value, current_user.id)

    if reaction do
      "hero-#{value}-solid"
    else
      "hero-#{value}"
    end
  end

  defp decrypt(b64cipher) do
    {:ok, b64dec} = Base.decode64(b64cipher, ignore: :whitespace)
    {:ok, dec} = Tr.Vault.decrypt(b64dec)

    dec
  end

  defp decrypt_by_path(slug) do
    path =
      Path.join([
        Application.app_dir(:tr),
        "./priv/encrypted/#{Gettext.get_locale(TrWeb.Gettext)}",
        "#{slug}.md"
      ])

    file = File.read!(path)

    decrypt(file)
  end

  @doc """
  Whether a post's `image` is shown as the hero above the article. Generic
  logos (any file whose name starts with `logo`) are not: they say nothing
  about the post. `nil` or an empty value shows nothing either.
  """
  @spec show_hero?(String.t() | nil) :: boolean()
  def show_hero?(image) when is_binary(image) and image != "" do
    not (image |> Path.basename() |> String.starts_with?("logo"))
  end

  def show_hero?(_image), do: false

  defp reaction_class(icon) do
    ["lumen-react", String.ends_with?(icon, "-solid") && "lumen-react--on"]
  end

  defp render_sponsor_gate(assigns) do
    ~H"""
    <p class="lumen-post__gate">
      {gettext("To see the full page, please visit the")}
      <.link href="https://github.com/sponsors/kainlite#sponsors">
        {gettext("sponsor's page.")}
      </.link>
    </p>
    """
  end
end
