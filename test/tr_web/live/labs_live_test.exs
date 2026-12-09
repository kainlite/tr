defmodule TrWeb.LabsLiveTest do
  use TrWeb.ConnCase, async: false

  import Phoenix.LiveViewTest

  defp doc(html), do: Floki.parse_document!(html)

  describe "Labs index" do
    test "renders the header and intro", %{conn: conn} do
      {:ok, _lv, html} = live(conn, ~p"/labs")
      document = doc(html)

      assert [title] = Floki.find(document, "#labs-root h1.lumen-page-title")
      assert Floki.text(title) =~ "Interactive Labs"

      assert [lede] = Floki.find(document, "#labs-root .lumen-page-head p.lumen-page-lede")
      assert Floki.text(lede) =~ "Hands-on challenges you finish right here in your browser."
      refute html =~ "ls /labs"
    end

    test "shows overall progress as a count and a meter the client fills in", %{conn: conn} do
      {:ok, _lv, html} = live(conn, ~p"/labs")
      [progress] = html |> doc() |> Floki.find(".lumen-labs__progress")

      assert [_] = Floki.find(progress, ".lumen-meter [data-labs-bar]")
      assert progress |> Floki.find("[data-labs-done]") |> Floki.text() == "0"
      assert progress |> Floki.find("[data-labs-total]") |> Floki.text() == "#{Tr.Labs.count()}"
    end

    test "lists the learning tracks", %{conn: conn} do
      {:ok, _lv, html} = live(conn, ~p"/labs")

      assert html =~ "Learn Linux"
      assert html =~ "Learn Kubernetes"
      assert html =~ "Networking &amp; SSH"
    end

    test "indexes every track at the top of the page with an in-page link", %{conn: conn} do
      {:ok, _lv, html} = live(conn, ~p"/labs")
      document = doc(html)

      assert [index] = Floki.find(document, "nav.lumen-labs__index[aria-label][data-toc]")
      # Its name says what it is for, and differs from the "Tracks" heading of the cards below.
      assert Floki.attribute(index, "aria-label") == ["Jump to a track"]
      assert document |> Floki.find("#labs-tracks-title") |> Floki.text() == "Tracks"
      links = Floki.find(index, "a")
      tracks = Tr.Labs.tracks()

      assert Floki.attribute(links, "href") == Enum.map(tracks, &"#track-#{&1.slug}")
      assert Floki.attribute(links, "data-index-track") == Enum.map(tracks, & &1.slug)

      for {link, track} <- Enum.zip(links, tracks) do
        assert Floki.text(link) =~ track.title

        assert link |> Floki.find("[data-track-count]") |> Floki.text() =~
                 "0 / #{length(track.labs)}"

        assert [_] = Floki.find(document, "section#track-#{track.slug}.lumen-track")
      end

      # The index comes before the track cards it points at.
      [{index_at, _}] = :binary.matches(html, ~s(class="lumen-labs__index"))
      [{first_track_at, _} | _] = :binary.matches(html, ~s(id="track-))
      assert index_at < first_track_at
    end

    test "renders each track as a card with its labs, meter and rewards", %{conn: conn} do
      {:ok, _lv, html} = live(conn, ~p"/labs")
      document = doc(html)

      for track <- Tr.Labs.tracks() do
        [card] = Floki.find(document, "section#track-#{track.slug}")
        assert card |> Floki.attribute("class") |> hd() =~ "lumen-card"
        assert card |> Floki.find("h3.lumen-track__title") |> Floki.text() == track.title
        assert [_] = Floki.find(card, ".lumen-meter [data-track-bar]")

        rows = Floki.find(card, "ol.lumen-track__labs a.lumen-lab")
        assert Floki.attribute(rows, "data-lab-id") == Enum.map(track.labs, & &1.id)

        for row <- rows do
          assert [href] = Floki.attribute(row, "href")
          assert href =~ ~r{^/en/blog/[^#]+#.+}
          assert [_] = Floki.find(row, "[data-lab-check]")
        end

        [rewards] = Floki.find(card, "[data-track-rewards]")
        assert Floki.attribute(rewards, "hidden") != []
        assert [_] = Floki.find(rewards, "button.lumen-btn.lumen-btn--quiet[data-cert]")
        assert [_] = Floki.find(rewards, "button.lumen-btn.lumen-btn--quiet[data-copy-badge]")
      end
    end

    test "renders the streak as a hidden three-stat card the client reveals", %{conn: conn} do
      {:ok, _lv, html} = live(conn, ~p"/labs")
      [streak] = html |> doc() |> Floki.find("[data-streak]")

      assert Floki.attribute(streak, "hidden") != []
      assert streak |> Floki.attribute("class") |> hd() =~ "lumen-card"
      assert length(Floki.find(streak, "dl.lumen-streak__stats > div")) == 3

      for hook <- ~w(data-streak-current data-streak-longest data-streak-total) do
        assert [_] = Floki.find(streak, "dd[#{hook}]")
      end

      assert [_] = Floki.find(streak, "[data-heatmap][aria-hidden=true]")
    end

    test "renders lab rows with completion hooks for the client", %{conn: conn} do
      {:ok, _lv, html} = live(conn, ~p"/labs")

      assert html =~ "data-lab-id"
      assert html =~ "data-track"
      assert html =~ ~s(phx-hook="LabProgress")
    end

    test "lists posts that contain labs and links into them", %{conn: conn} do
      {:ok, _lv, html} = live(conn, ~p"/labs")

      assert html =~ "Posts with labs"
      assert html =~ "/en/blog/my_local_environment#"

      links = html |> doc() |> Floki.find("ul.lumen-labs__posts li a")
      assert length(links) == length(Tr.Labs.by_post())
      assert "/en/blog/my_local_environment" in Floki.attribute(links, "href")
    end

    test "uses no old colour classes", %{conn: conn} do
      {:ok, _lv, html} = live(conn, ~p"/labs")
      [root] = html |> doc() |> Floki.find("#labs-root")

      classes = root |> Floki.find("[class]") |> Floki.attribute("class") |> Enum.join(" ")

      refute classes =~
               ~r/\b(terminal-|accent-|text-accent|bg-accent|border-accent|danger|zinc-|gray-|slate-|emerald-|yellow-|blue-|red-|green-|amber-|text-white|text-black|bg-white|bg-black|dark:)/

      for style <- root |> Floki.find("[style]") |> Floki.attribute("style") do
        refute style =~ ~r/#[0-9a-fA-F]{3,8}\b|rgba?\(|hsla?\(|oklch\(/
      end
    end

    test "the Spanish page is translated", %{conn: conn} do
      {:ok, _lv, html} = live(conn, ~p"/es/labs")
      document = doc(html)

      assert document |> Floki.find("h1.lumen-page-title") |> Floki.text() =~ "Labs interactivos"
      assert document |> Floki.find("#labs-tracks-title") |> Floki.text() == "Recorridos"
      assert document |> Floki.find("#labs-posts-title") |> Floki.text() == "Artículos con labs"

      assert document |> Floki.find("nav.lumen-labs__index") |> Floki.attribute("aria-label") ==
               ["Ir a un recorrido"]

      assert html =~ "/es/blog/my_local_environment#"
    end

    test "each lab's kind is named in the page's language", %{conn: conn} do
      for {path, vm, drill} <- [
            {~p"/en/labs", "real VM", "drill"},
            {~p"/es/labs", "VM real", "ejercicio"}
          ] do
        {:ok, _lv, html} = live(conn, path)

        kinds =
          html
          |> doc()
          |> Floki.find("a.lumen-lab > .lumen-meta")
          |> Enum.map(&Floki.text/1)
          |> Enum.uniq()
          |> Enum.sort()

        assert kinds == Enum.sort([vm, drill]), "#{path}: #{inspect(kinds)}"
      end
    end
  end
end
