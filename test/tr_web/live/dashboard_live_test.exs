defmodule TrWeb.DashboardLiveTest do
  use TrWeb.ConnCase, async: false

  import Phoenix.LiveViewTest
  import Tr.AccountsFixtures

  describe "Dashboard page" do
    test "an annonymous user cannot render admin dashboard page", %{conn: conn} do
      conn =
        conn
        |> live(~p"/admin/dashboard")

      assert conn ==
               {:error,
                {:redirect,
                 %{to: "/", flash: %{"error" => "You must be an admin to access this page."}}}}
    end

    test "an admin can render the admin dashboard page", %{conn: conn} do
      {:ok, _lv, html} =
        conn
        |> log_in_user(admin_user_fixture())
        |> live(~p"/admin/dashboard")

      document = Floki.parse_document!(html)

      assert [title] = Floki.find(document, "main h1.lumen-page-title")
      assert Floki.text(title) =~ "Dashboard"
      refute html =~ "sre-dashboard"
      assert html =~ "Registered Users"
      assert html =~ "Total Reactions"
      assert html =~ "Posts (EN)"
      assert html =~ "Posts (ES)"

      sections =
        document |> Floki.find("main h2.lumen-section-title") |> Enum.map(&Floki.text/1)

      for section <-
            ~w(System Content Engagement) ++
              ["Active Rooms", "Most Reacted", "Most Commented", "Moderation"] ++
              ["Recent Users", "Cross-Posting"] do
        assert String.trim(section) in Enum.map(sections, &String.trim/1),
               "missing section #{section}"
      end

      refute html =~ "## "
    end

    test "the dashboard is drawn with the kit and keeps its table headers", %{conn: conn} do
      _comment = Tr.PostFixtures.comment_fixture()

      {:ok, lv, html} =
        conn
        |> log_in_user(admin_user_fixture())
        |> live(~p"/admin/dashboard")

      document = Floki.parse_document!(html)
      [main] = Floki.find(document, "main")
      main_html = Floki.raw_html(main)

      for header <- ~w(id slug email body actions) do
        assert Floki.find(document, "table#comments th") |> Enum.any?(&(Floki.text(&1) == header))
      end

      assert Floki.find(document, ".lumen-stats .lumen-card.lumen-stat .lumen-stat__value") != []
      assert has_element?(lv, "table#comments a.lumen-btn", "approve")
      assert has_element?(lv, "table#comments a.lumen-btn.lumen-btn--danger", "delete")
      assert has_element?(lv, ".lumen-card .lumen-hint", "No active rooms")

      for old <- ~w(terminal- zinc- accent-light text-danger yellow-) do
        refute main_html =~ old, "the dashboard still uses #{old}"
      end

      refute main_html =~ "[approve]"
      refute main_html =~ "[delete]"
    end

    test "on a phone each table scrolls in a named box that shows there is more to the side", %{
      conn: conn
    } do
      _comment = Tr.PostFixtures.comment_fixture()

      {:ok, _lv, html} =
        conn
        |> log_in_user(admin_user_fixture())
        |> live(~p"/admin/dashboard")

      document = Floki.parse_document!(html)

      boxes = Floki.find(document, ".lumen-table-scroll")

      assert boxes |> Enum.flat_map(&Floki.find(&1, "table")) |> Floki.attribute("id") ==
               ~w(comments users cross-posts)

      for box <- boxes do
        assert Floki.attribute(box, "tabindex") == ["0"]
        assert Floki.attribute(box, "role") == ["region"]
        assert Floki.attribute(box, "aria-label") == ["Scrollable table"]
      end

      # The approve and delete buttons sit in the comments table's last column, inside that box.
      assert [_, _] =
               Floki.find(
                 document,
                 ".lumen-table-scroll table#comments tbody tr td:last-child a.lumen-btn"
               )
    end
  end
end
