defmodule TrWeb.Integration.PaletteIntegrationTest do
  use TrWeb.FeatureCase, async: false
  use Wallaby.Feature

  import Wallaby.Query

  describe "Search palette" do
    test "opens from the nav, filters posts and moves the selection with the keyboard", %{
      session: session
    } do
      session
      |> visit("/en/blog")
      |> click(css("button[data-open-palette]"))
      |> assert_has(css(".tr-palette [role=dialog]"))
      |> fill_in(css(".tr-palette-input"), with: "kubernetes")
      |> assert_has(css(".tr-palette-item", minimum: 2))
      |> assert_has(css(".tr-palette-item.tr-palette-active[aria-selected=true]", count: 1))
      |> send_keys([:down_arrow])
      |> assert_has(css("#tr-palette-option-1.tr-palette-active"))
      |> send_keys([:escape])
      |> refute_has(css(".tr-palette [role=dialog]"))
    end

    test "Escape closes it wherever focus is, Tab stays inside, and the trigger says so", %{
      session: session
    } do
      session =
        session
        |> visit("/en/blog")
        |> assert_has(css("[data-phx-main].phx-connected"))
        |> assert_has(css("button[data-open-palette][aria-expanded=false]"))
        |> click(css("button[data-open-palette]"))
        |> assert_has(css(".tr-palette [role=dialog]"))
        |> assert_has(css("button[data-open-palette][aria-expanded=true]"))

      # A click on the panel's hint row (padding, not a control) keeps focus inside the dialog.
      session = click(session, css(".tr-palette-hints"))
      assert in_palette?(session)

      # Tab, forwards and backwards, never leaves it.
      for keys <- [[:tab], [:tab], [:shift, :tab], [:tab]] do
        send_keys(session, keys)
        assert in_palette?(session)
      end

      # With focus on the close button, Escape still closes it, and focus goes back to the opener.
      session
      |> execute_script("document.querySelector('.tr-palette-close').focus()")
      |> send_keys([:escape])
      |> refute_has(css(".tr-palette [role=dialog]"))
      |> assert_has(css("button[data-open-palette][aria-expanded=false]"))
    end

    test "a query with no match says so in the page's language", %{session: session} do
      session
      |> visit("/es/blog")
      |> click(css("button[data-open-palette]"))
      |> fill_in(css(".tr-palette-input"), with: "zzzz-nothing-matches")
      |> assert_has(css(".tr-palette-empty", text: "Sin resultados"))
      |> refute_has(css(".tr-palette-item"))
    end

    test "lists the nav's destinations, contact included, and opens the one chosen", %{
      session: session
    } do
      session =
        session
        |> visit("/en/blog")
        |> click(css("button[data-open-palette]"))
        |> assert_has(css(".tr-palette [role=dialog]"))

      for label <- ["Home", "Products", "Blog", "Labs", "About", "Contact"] do
        assert_has(session, css(".tr-palette-item .tr-palette-label", text: label))
      end

      session
      |> fill_in(css(".tr-palette-input"), with: "contact")
      |> assert_has(css(".tr-palette-item", count: 1))
      |> send_keys([:enter])
      |> assert_has(css("h1.lumen-page-title"))

      assert current_path(session) == "/en/contact"
    end

    test "the close button closes it on a page without a LiveView", %{session: session} do
      session
      |> visit("/en/about")
      |> click(css("button[data-open-palette]"))
      |> assert_has(css(".tr-palette-item", minimum: 1))
      |> click(css(".tr-palette-close"))
      |> refute_has(css(".tr-palette [role=dialog]"))
    end
  end

  defp in_palette?(session) do
    Wallaby.Browser.execute_script(
      session,
      "return !!document.activeElement.closest('.tr-palette-box')",
      fn value -> send(self(), {:in_palette, value}) end
    )

    receive do
      {:in_palette, value} -> value
    after
      5_000 -> flunk("execute_script returned nothing")
    end
  end

  describe "Error page" do
    test "an unknown page shows the 404 page with the shared nav and a link home", %{
      session: session
    } do
      session
      |> visit("/en/no-such-page")
      |> assert_has(css("nav.lumen-nav__pill"))
      |> assert_has(css(".lumen-addr", text: "0x0000DEAD"))
      |> assert_has(css("main a.lumen-btn[href='/en']"))
    end
  end
end
