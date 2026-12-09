defmodule TrWeb.BlogLiveTest do
  use TrWeb.ConnCase, async: false

  import Phoenix.LiveViewTest

  describe "Blog page" do
    test "renders blog page", %{conn: conn} do
      {:ok, _lv, html} =
        conn
        |> live(~p"/blog")

      assert html =~ "Upgrading K3S with system-upgrade-controller"
    end

    test "blog page lists multiple articles", %{conn: conn} do
      {:ok, lv, _html} =
        conn
        |> live(~p"/blog")

      [_featured | listed] = Tr.Blog.posts("en")
      assert length(listed) > 1

      document = lv |> render() |> Floki.parse_document!()

      for post <- listed do
        assert Floki.find(document, ~s|main [id="#{post.id}"] a[href="/en/blog/#{post.id}"]|) !=
                 [],
               "the list has no item for #{post.id}"
      end
    end

    test "blog page shows article metadata", %{conn: conn} do
      {:ok, _lv, html} =
        conn
        |> live(~p"/blog")

      # Posts should have dates and tags rendered
      assert html =~ "202"
    end

    test "the latest post is the featured card and is not repeated in the rows", %{conn: conn} do
      {:ok, lv, _html} = live(conn, ~p"/en/blog")
      document = lv |> render() |> Floki.parse_document!()
      latest = Tr.Blog.get_latest_post("en", 1)

      assert [card] = Floki.find(document, ~s|[data-role="featured"]|)
      assert Floki.attribute(card, "id") == [latest.id]
      assert [_] = Floki.find(card, ~s|h2 a[href="/en/blog/#{latest.id}"]|)
      assert Floki.text(card) =~ latest.title
      assert Floki.text(card) =~ "Latest post"
      assert Floki.text(card) =~ "min read"

      assert [rows] = Floki.find(document, "#posts")
      assert Floki.find(rows, ~s|[id="#{latest.id}"]|) == []
      assert Floki.find(rows, ~s|a[href="/en/blog/#{latest.id}"]|) == []

      assert length(Floki.find(rows, "article")) == length(Tr.Blog.posts("en")) - 1
    end

    test "each row carries its title, date and tag links", %{conn: conn} do
      {:ok, lv, _html} = live(conn, ~p"/en/blog")
      document = lv |> render() |> Floki.parse_document!()
      [_latest, post | _] = Tr.Blog.posts("en")

      assert [row] = Floki.find(document, ~s|#posts article[id="#{post.id}"]|)
      assert row |> Floki.find("h2") |> Floki.text() |> String.trim() == post.title

      assert row |> Floki.find("time") |> Floki.attribute("datetime") == [
               Date.to_iso8601(post.date)
             ]

      tag_links = row |> Floki.find("a.lumen-tag") |> Floki.attribute("href")
      assert tag_links == Enum.map(post.tags, &"/en/blog/tags/#{&1}")
    end

    test "titles the page Blog, links the tags near the top and drops the terminal lines", %{
      conn: conn
    } do
      {:ok, lv, html} = live(conn, ~p"/en/blog")
      document = lv |> render() |> Floki.parse_document!()

      assert [title] = Floki.find(document, "h1.lumen-page-title")
      assert Floki.text(title) |> String.trim() == "Blog"
      assert [_] = Floki.find(document, ~s|header a[href="/en/blog/tags"]|)

      refute html =~ "whoami"
      refute html =~ "terminal-"
      refute html =~ "accent-light"
    end

    test "ends with the post list, with no donation line", %{conn: conn} do
      {:ok, lv, _html} = live(conn, ~p"/en/blog")
      html = render(lv)
      document = Floki.parse_document!(html)

      assert Floki.find(document, ~s|[data-role="support"]|) == []
      refute html =~ "Support this blog"
      refute html =~ "buymeacoffee"
      refute html =~ "github.com/sponsors"
      assert [_] = Floki.find(document, "#posts.lumen-rows")
    end

    test "the Spanish list links Spanish posts and tags", %{conn: conn} do
      {:ok, lv, _html} = live(conn, ~p"/es/blog")
      document = lv |> render() |> Floki.parse_document!()
      latest = Tr.Blog.get_latest_post("es", 1)

      assert [card] = Floki.find(document, ~s|[data-role="featured"]|)
      assert Floki.text(card) =~ "Último artículo"
      assert [_] = Floki.find(card, ~s|a[href="/es/blog/#{latest.id}"]|)
      assert [_] = Floki.find(document, ~s|header a[href="/es/blog/tags"]|)
      refute Floki.text(document) =~ "Apoyá este blog"

      hrefs = document |> Floki.find("#posts a") |> Floki.attribute("href")
      assert hrefs != []
      assert Enum.all?(hrefs, &String.starts_with?(&1, "/es/blog/"))
    end

    test "page contains navigation elements", %{conn: conn} do
      {:ok, lv, _html} =
        conn
        |> live(~p"/blog")

      assert has_element?(lv, "nav[aria-label] a[href='/en/blog']")
      assert has_element?(lv, "nav[aria-label] a[href='/en/labs']")
    end
  end
end
