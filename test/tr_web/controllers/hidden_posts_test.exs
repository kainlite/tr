defmodule TrWeb.HiddenPostsTest do
  @moduledoc """
  The four Docker course posts are hidden with `published: false` in both language halves. A
  hidden post is unreachable and unlisted everywhere, for everyone, and no page links to it.
  """
  use TrWeb.ConnCase, async: false

  import Phoenix.LiveViewTest

  @hidden ~w(docker-course-intro what-is-a-container-image what-exactly-is-a-volume
             docker-advanced-scenarios)

  defp mentions_hidden(body), do: Enum.filter(@hidden, &String.contains?(body, &1))

  defp hidden_paths do
    for path <- Path.wildcard("priv/posts/**/*.md"),
        post_id(path) in @hidden,
        do: path
  end

  # priv/posts/2024/10-15-what-exactly-is-a-volume.md -> what-exactly-is-a-volume
  defp post_id(path) do
    path |> Path.basename(".md") |> String.split("-", parts: 3) |> List.last()
  end

  test "each hidden post is marked unpublished in both language halves of its file" do
    assert length(hidden_paths()) == 4

    for path <- hidden_paths() do
      [{en, _}, {es, _}] = MultiParser.parse(path, File.read!(path))

      assert en.published == false, "#{path}: the English half is published"
      assert es.published == false, "#{path}: the Spanish half is published"
    end
  end

  describe "their own URLs" do
    for id <- @hidden, path <- ["/en/blog/#{id}", "/es/blog/#{id}", "/blog/#{id}"] do
      test "#{path} is a 404", %{conn: conn} do
        # NotFoundError carries plug_status 404, which the endpoint renders as the 404 page.
        assert {404, _headers, _body} = assert_error_sent(404, fn -> get(conn, unquote(path)) end)
      end
    end
  end

  test "no lookup in Tr.Blog returns them, in either language" do
    lists = [
      Tr.Blog.posts("en"),
      Tr.Blog.posts("es"),
      Tr.Blog.all_posts(),
      Tr.Blog.published_posts(),
      Tr.Blog.recent_posts("en", 1000),
      Tr.Blog.encrypted_posts("en"),
      Tr.Blog.encrypted_posts("es")
    ]

    for list <- lists do
      assert Enum.filter(list, &(&1.id in @hidden)) == []
    end

    for id <- @hidden do
      refute id in Tr.Blog.all_slugs()
      assert Tr.Blog.get_post_by_slug(id) == nil
      assert Tr.Blog.get_post_by_slug("en", id) == nil
      assert Tr.Blog.get_post_by_slug("es", id) == nil
      assert Tr.Blog.take([id]) == [nil]
      assert_raise Tr.Blog.NotFoundError, fn -> Tr.Blog.get_post_by_id!(id) end
      assert_raise Tr.Blog.NotFoundError, fn -> Tr.Blog.get_post_by_id!("en", id) end
      assert_raise Tr.Blog.NotFoundError, fn -> Tr.Blog.get_post_by_id!("es", id) end
    end

    # The tag only these posts carried is gone with them.
    refute "docker-course" in Tr.Blog.all_tags()

    for post <- Tr.Blog.posts("en") do
      assert Enum.filter(Tr.Blog.related_posts(post, "en", 1000), &(&1.id in @hidden)) == []
    end
  end

  test "the feeds, the sitemap and llms.txt do not list them", %{conn: conn} do
    for path <- ~w(/sitemap.xml /index.xml /es/index.xml /index.json /es/index.json /llms.txt) do
      body = conn |> get(path) |> response(200)
      assert mentions_hidden(body) == [], "#{path} lists #{inspect(mentions_hidden(body))}"
    end
  end

  test "no page lists or links to them", %{conn: conn} do
    for path <- ~w(/ /en /es /en/blog /es/blog /en/blog/tags /es/blog/tags /en/blog/tags/docker
                   /es/blog/tags/docker /en/labs /es/labs /en/about /no-such-page) do
      body = conn |> get(path) |> Map.fetch!(:resp_body)
      assert mentions_hidden(body) == [], "#{path} mentions #{inspect(mentions_hidden(body))}"
    end

    assert {404, _headers, _body} =
             assert_error_sent(404, fn -> get(conn, "/en/blog/tags/docker-course") end)
  end

  test "search does not find them", %{conn: conn} do
    Tr.Search.load()
    Tr.Search.await_ready(15_000)

    for q <- ["docker volume", "container image", "overlay", "docker course", "buildah"] do
      refs = q |> Tr.Search.search() |> Enum.map(& &1.ref)
      assert Enum.filter(refs, &(&1 in @hidden)) == [], "searching #{q} finds a hidden post"
    end

    {:ok, lv, _html} = live(conn, ~p"/en/blog/search")

    html =
      lv
      |> form("form", search: %{q: "docker"})
      |> render_change()

    assert mentions_hidden(html) == []
  end

  test "the labs offer nothing that links to them", %{conn: conn} do
    for lab <- Tr.Labs.all_labs(), do: refute(lab.post_id in @hidden, lab.id)
    for group <- Tr.Labs.by_post(), do: refute(group.post_id in @hidden)

    {:ok, _lv, html} = live(conn, ~p"/en/labs")
    assert mentions_hidden(html) == []
  end

  describe "every post link the site renders" do
    # Internal links to a post: /en/blog/<id> or /es/blog/<id>, not the tags or search pages.
    defp post_links(html) do
      ~r{href="/(en|es)/blog/([^/"#?]+)}
      |> Regex.scan(html, capture: :all_but_first)
      |> Enum.reject(fn [_locale, id] -> id in ~w(tags search) end)
      |> Enum.uniq()
    end

    test "on /labs, the home pages, the blog lists and in the palette index resolves to a published post",
         %{conn: conn} do
      published = %{
        "en" => MapSet.new(Tr.Blog.posts("en"), & &1.id),
        "es" => MapSet.new(Tr.Blog.posts("es"), & &1.id)
      }

      for path <- ~w(/en/labs /es/labs / /en /es /en/blog /es/blog) do
        html = conn |> get(path) |> html_response(200)

        [index] =
          html |> Floki.parse_document!() |> Floki.find("script#tr-post-index")

        palette =
          for %{"u" => url} <- index |> Floki.text(js: true) |> Jason.decode!(),
              do: ~s(href="#{url}")

        links = post_links(html) ++ post_links(Enum.join(palette, " "))
        assert links != [], "#{path} has no post links to check"

        for [locale, id] <- links do
          assert id in published[locale],
                 "#{path} links to /#{locale}/blog/#{id}, which is not a published post"
        end
      end
    end
  end
end
