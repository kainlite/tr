defmodule MultiParser do
  @moduledoc """
    Custom parser for the blog posts
  """
  def parse(_path, contents) do
    parse_lang(contents)
  end

  defp parse_lang(contents) do
    case :binary.split(contents, ["\n---lang---\n", "\r\n---lang---\r\n"]) do
      [en] -> [convert(en), convert(en)]
      [en, es] -> [convert(en), convert(es)]
    end
  end

  defp convert(contents) do
    case :binary.split(contents, ["\n---\n", "\r\n---\r\n"]) do
      [_] ->
        {:error, "could not find separator ---"}

      [code, body] ->
        case Code.eval_string(code, []) do
          {%{} = attrs, _} ->
            {attrs, body}

          {other, _} ->
            {:error, "expected attributes to return a map, got: #{inspect(other)}"}
        end
    end
  end
end

defmodule Tr.Blog do
  @moduledoc """
    This module is responsible for managing the blog posts
  """
  alias Tr.Blog.Post
  alias Tr.Telemetry.Spans

  use NimblePublisher,
    build: Post,
    from: Application.app_dir(:tr, "priv/posts/**/*.md"),
    as: :posts,
    highlighters: [],
    parser: MultiParser

  # Post-process every rendered post: add heading anchors + a table of contents
  # and turn `> [!WARNING]` blockquotes into callouts. Done here (not in
  # Post.build) so the compile-time dependency on Tr.Blog.Enhance is explicit.
  @posts Enum.map(@posts, fn post ->
           {body, toc} = Tr.Blog.Enhance.process(post.body, post.lang)
           %{post | body: body, toc: toc}
         end)

  # All posts marked as published, sorted by date desc, split by locale.
  # Date filtering happens at runtime so future-dated posts auto-release.
  @published_posts @posts |> Enum.filter(&(&1.published == true))

  @en_posts @published_posts
            |> Enum.sort_by(& &1.date, {:desc, Date})
            |> Enum.filter(&(&1.lang == "en"))

  @es_posts @published_posts
            |> Enum.sort_by(& &1.date, {:desc, Date})
            |> Enum.filter(&(&1.lang == "es"))

  # A series is a title prefix (the text before the first ": ") that two or more posts marked
  # published share in one language. Future-dated parts count, so a series reads as one from its
  # first article on.
  @series_prefixes (for lang <- ["en", "es"], into: %{} do
                      prefixes =
                        @published_posts
                        |> Enum.filter(&(&1.lang == lang))
                        |> Enum.flat_map(fn post ->
                          case String.split(post.title, ": ", parts: 2) do
                            [prefix, rest] when rest != "" -> [prefix]
                            _ -> []
                          end
                        end)
                        |> Enum.frequencies()
                        |> Enum.filter(fn {_prefix, count} -> count >= 2 end)
                        |> Enum.map(fn {prefix, _count} -> prefix end)
                        |> Enum.sort()

                      {lang, prefixes}
                    end)

  defp filter_by_date(posts) do
    tomorrow = Date.add(Date.utc_today(), 1)
    Enum.filter(posts, &Date.before?(&1.date, tomorrow))
  end

  def posts(locale) do
    if locale == "en", do: filter_by_date(@en_posts), else: filter_by_date(@es_posts)
  end

  def all_posts, do: filter_by_date(@published_posts)

  @doc "Every post marked published in both languages, including those dated in the future."
  def published_posts, do: @published_posts

  def all_slugs do
    all_posts()
    |> Enum.filter(&(&1.lang == "en"))
    |> Enum.map(& &1.id)
    |> Enum.sort()
  end

  def all_tags do
    all_posts()
    |> Enum.filter(&(&1.lang == "en"))
    |> Enum.flat_map(& &1.tags)
    |> Enum.uniq()
    |> Enum.sort()
  end

  @doc """
  The title prefixes that name a series in `locale`: each is shared by two or
  more published posts in that language.
  """
  @spec series_prefixes(String.t()) :: [String.t()]
  def series_prefixes(locale), do: Map.get(@series_prefixes, locale, [])

  @doc "The posts in `locale` tagged `tag`, newest first."
  def by_tag(locale, tag),
    do: locale |> get_posts_by_tag!(tag) |> Enum.sort_by(& &1.date, {:desc, Date})

  def recent_posts(locale \\ "en", num \\ 5), do: Enum.take(posts(locale), num)
  def get_latest_post(locale \\ "en", num \\ 1), do: Enum.at(Enum.take(posts(locale), num), 0)

  def encrypted_posts(locale),
    do: Enum.filter(all_posts(), &(&1.encrypted_content == true && &1.lang == locale))

  defmodule NotFoundError, do: defexception([:message, plug_status: 404])

  def get_post_by_id!(id) do
    Spans.trace("blog.get_post", %{"post.id" => id}, fn ->
      Enum.find(all_posts(), &(&1.id == id)) ||
        raise NotFoundError, "post with id=#{id} not found"
    end)
  end

  def get_post_by_slug(slug) do
    Spans.trace("blog.get_post_by_slug", %{"post.slug" => slug}, fn ->
      Enum.find(all_posts(), &(&1.id == slug)) || nil
    end)
  end

  def get_posts_by_tag!(locale, tag) do
    case Enum.filter(all_posts(), &(tag in &1.tags && &1.lang == locale)) do
      [] -> raise NotFoundError, "posts with tag=#{tag} not found"
      posts -> posts
    end
  end

  def get_post_by_id!(locale, id) do
    Spans.trace("blog.get_post", %{"post.id" => id, "locale" => locale}, fn ->
      Enum.find(all_posts(), &(&1.id == id && &1.lang == locale)) ||
        raise NotFoundError, "post with id=#{id} not found"
    end)
  end

  def get_post_by_slug(locale, slug) do
    Spans.trace("blog.get_post_by_slug", %{"post.slug" => slug, "locale" => locale}, fn ->
      Enum.find(all_posts(), &(&1.id == slug && &1.lang == locale)) || nil
    end)
  end

  def take(ids) do
    Spans.trace("blog.take", %{}, fn ->
      Enum.map(ids, fn id ->
        Enum.find(all_posts(), &(&1.id == id))
      end)
    end)
  end

  @doc """
  Returns the estimated reading time in minutes for a post.
  Strips HTML tags, counts words, divides by 200 words per minute.
  Returns at least 1.
  """
  def reading_time(post) do
    word_count =
      post.body
      |> String.replace(~r/<[^>]+>/, " ")
      |> String.split(~r/\s+/, trim: true)
      |> length()

    max(div(word_count, 200), 1)
  end

  @doc """
  Returns up to `count` related posts ranked by tag overlap.
  Excludes the given post itself.
  """
  def related_posts(post, locale, count \\ 3) do
    Spans.trace("blog.related_posts", %{"post.id" => post.id}, fn ->
      posts(locale)
      |> Enum.reject(&(&1.id == post.id))
      |> Enum.map(fn p ->
        overlap = length(post.tags -- (post.tags -- p.tags))
        {p, overlap}
      end)
      |> Enum.sort_by(fn {_, overlap} -> overlap end, :desc)
      |> Enum.take(count)
      |> Enum.map(fn {p, _} -> p end)
    end)
  end
end
