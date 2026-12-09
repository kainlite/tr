defmodule TrWeb.SearchLiveTest do
  use TrWeb.ConnCase, async: false

  import Phoenix.LiveViewTest

  describe "Search page" do
    test "renders search page", %{conn: conn} do
      {:ok, _lv, html} =
        conn
        |> live(~p"/blog/search")

      assert html =~ "Try full terms"
    end

    test "search by term", %{conn: conn} do
      {:ok, lv, _html} =
        conn
        |> live(~p"/blog/search")

      result =
        form(lv, "#search_form", %{
          "search" => %{"q" => "linux"}
        })
        |> render_submit()

      assert result =~ "linux"
    end

    test "search with no results shows appropriate message", %{conn: conn} do
      {:ok, lv, _html} =
        conn
        |> live(~p"/blog/search")

      result =
        form(lv, "#search_form", %{
          "search" => %{"q" => "xyznonexistentterm123"}
        })
        |> render_submit()

      refute result =~ "<article"
    end

    test "a matching term lists the posts as rows", %{conn: conn} do
      assert :ok = Tr.Search.await_ready()
      {:ok, lv, _html} = live(conn, ~p"/en/blog/search")

      document =
        lv
        |> form("#search_form", %{"search" => %{"q" => "kubernetes"}})
        |> render_submit()
        |> Floki.parse_document!()

      rows = Floki.find(document, "#search-results article")
      assert rows != []

      for row <- rows do
        [id] = Floki.attribute(row, "id")
        assert [_] = Floki.find(row, ~s|h2 a[href="/en/blog/#{id}"]|)
        assert [_] = Floki.find(row, "time[datetime]")
      end

      assert Floki.find(document, ~s|[data-role="empty"]|) == []
    end

    test "a term with no match says so and lists nothing", %{conn: conn} do
      assert :ok = Tr.Search.await_ready()
      {:ok, lv, _html} = live(conn, ~p"/en/blog/search")

      document =
        lv
        |> form("#search_form", %{"search" => %{"q" => "xyznonexistentterm123"}})
        |> render_submit()
        |> Floki.parse_document!()

      assert Floki.find(document, "#search-results article") == []
      assert [empty] = Floki.find(document, ~s|[data-role="empty"]|)
      assert Floki.text(empty) =~ "No posts match"
      assert Floki.text(empty) =~ "xyznonexistentterm123"
    end

    test "before a search there is neither a result nor the empty message", %{conn: conn} do
      {:ok, lv, _html} = live(conn, ~p"/en/blog/search")
      document = lv |> render() |> Floki.parse_document!()

      assert Floki.find(document, "#search-results article") == []
      assert Floki.find(document, ~s|[data-role="empty"]|) == []
    end

    test "the input is the kit input with a label and keeps the typed term", %{conn: conn} do
      {:ok, lv, _html} = live(conn, ~p"/en/blog/search")

      document =
        lv
        |> form("#search_form", %{"search" => %{"q" => "linux"}})
        |> render_change()
        |> Floki.parse_document!()

      assert [input] = Floki.find(document, "#search_form input.lumen-input")
      assert Floki.attribute(input, "value") == ["linux"]
      [id] = Floki.attribute(input, "id")
      assert [_] = Floki.find(document, ~s|label.lumen-label[for="#{id}"]|)
      assert [_] = Floki.find(document, "h1.lumen-page-title")
    end

    test "the Spanish page shows the Spanish empty message", %{conn: conn} do
      assert :ok = Tr.Search.await_ready()
      {:ok, lv, _html} = live(conn, ~p"/es/blog/search")

      html =
        lv
        |> form("#search_form", %{"search" => %{"q" => "xyznonexistentterm123"}})
        |> render_submit()

      assert html =~ "Ningún artículo coincide con"
    end

    test "the input waits for a pause in typing and caps the term at 120 characters", %{
      conn: conn
    } do
      {:ok, _lv, html} = live(conn, ~p"/en/blog/search")

      assert [input] =
               html
               |> Floki.parse_document!()
               |> Floki.find("#search_form input[name='search[q]']")

      assert Floki.attribute(input, "phx-debounce") == ["300"]
      assert Floki.attribute(input, "maxlength") == ["120"]
    end

    test "odd input is escaped on the way back and never crashes the page", %{conn: conn} do
      assert :ok = Tr.Search.await_ready()
      {:ok, lv, _html} = live(conn, ~p"/en/blog/search")

      inputs = [
        ~s(say "hello" and 'bye'),
        "<script>alert(1)</script>",
        "100% %d %s %%",
        "   \t  ",
        String.duplicate("kubernetes ", 46)
      ]

      for q <- inputs do
        html = lv |> form("#search_form", %{"search" => %{"q" => q}}) |> render_submit()

        refute html =~ "<script>alert(1)</script>"
        assert Process.alive?(lv.pid)

        document = Floki.parse_document!(html)
        [input] = Floki.find(document, "#search_form input[name='search[q]']")
        [value] = Floki.attribute(input, "value")
        assert value == String.slice(q, 0, 120)

        empty = Floki.find(document, ~s|[data-role="empty"]|)

        if String.trim(q) == "" do
          assert empty == []
          assert Floki.find(document, "#search-results article") == []
        end
      end

      html =
        lv
        |> form("#search_form", %{"search" => %{"q" => "<script>alert(1)</script>"}})
        |> render_submit()

      assert html =~ "&lt;script&gt;alert(1)&lt;/script&gt;"
    end

    test "a term longer than the cap is cut on the server too", %{conn: conn} do
      {:ok, lv, _html} = live(conn, ~p"/en/blog/search")

      html =
        render_hook(lv, "search", %{"search" => %{"q" => String.duplicate("a", 500)}})

      [input] =
        html |> Floki.parse_document!() |> Floki.find("#search_form input[name='search[q]']")

      assert Floki.attribute(input, "value") == [String.duplicate("a", 120)]
    end

    test "search form has correct structure", %{conn: conn} do
      {:ok, _lv, html} =
        conn
        |> live(~p"/blog/search")

      assert html =~ "search_form"
      assert html =~ "search"
    end
  end
end
