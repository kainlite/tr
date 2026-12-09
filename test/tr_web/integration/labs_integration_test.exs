defmodule TrWeb.Integration.LabsIntegrationTest do
  use TrWeb.FeatureCase, async: false
  use Wallaby.Feature

  import Wallaby.Query

  alias Wallaby.Browser

  defp run_js(session, script) do
    Browser.execute_script(session, script, fn value -> send(self(), {:script, value}) end)

    receive do
      {:script, value} -> value
    after
      5_000 -> flunk("execute_script returned nothing for: #{script}")
    end
  end

  describe "Track rewards" do
    test "the certificate draws a cleaned name, capped at 40 characters", %{session: session} do
      track = hd(Tr.Labs.tracks())

      solved =
        Enum.map_join(track.labs, ";", fn lab ->
          "localStorage.setItem('tr:challenge:#{lab.id}', JSON.stringify({solved: true}))"
        end)

      session = visit(session, "/en/labs")
      run_js(session, solved <> "; return true;")

      session =
        session
        |> visit("/en/labs")
        |> assert_has(css("#track-#{track.slug} [data-track-rewards]:not([hidden])"))

      # The prompt answers with padding, a bell and a tab, and 60 letters; the drawn SVG is kept.
      run_js(session, """
      window.prompt = function () { return '  \\u0007Ada\\tLovelace' + 'x'.repeat(60) + '  '; };
      window.__cert = null;
      var RealImage = window.Image;
      window.Image = function () {
        var img = new RealImage();
        Object.defineProperty(img, 'src', { set: function (v) { window.__cert = v; } });
        return img;
      };
      return true;
      """)

      click(session, css("#track-#{track.slug} button[data-cert]"))

      svg =
        run_js(session, "return decodeURIComponent((window.__cert || '').split(',')[1] || '');")

      [name] = Regex.run(~r/font-size="52"[^>]*>([^<]*)</, svg, capture: :all_but_first)

      assert String.length(name) == 40
      assert String.starts_with?(name, "AdaLovelace")
      refute name =~ ~r/[\x00-\x1f]/
      assert name == String.trim(name)
    end

    test "reached from the nav by live navigation, the certificate and badge buttons work", %{
      session: session
    } do
      track = hd(Tr.Labs.tracks())

      session =
        session
        |> visit("/en/blog")
        |> assert_has(css("[data-phx-main].phx-connected"))

      # Survives only if the page is never reloaded.
      run_js(session, "window.__samePage = true; return true;")

      session =
        session
        |> click(css("nav.lumen-nav__pill a[href='/en/labs']"))
        |> assert_has(css("#labs-root"))
        |> assert_has(css("[data-phx-main].phx-connected"))

      assert run_js(session, "return window.__samePage === true && location.pathname;") ==
               "/en/labs"

      solved =
        Enum.map_join(track.labs, ";", fn lab ->
          "localStorage.setItem('tr:challenge:#{lab.id}', JSON.stringify({solved: true}))"
        end)

      # The progress hook re-reads storage when the window regains focus.
      run_js(session, solved <> "; window.dispatchEvent(new Event('focus')); return true;")
      assert_has(session, css("#track-#{track.slug} [data-track-rewards]:not([hidden])"))

      run_js(session, """
      window.prompt = function () { return 'Ada Lovelace'; };
      window.__cert = null;
      var RealImage = window.Image;
      window.Image = function () {
        var img = new RealImage();
        Object.defineProperty(img, 'src', { set: function (v) { window.__cert = v; } });
        return img;
      };
      window.__clip = null;
      navigator.clipboard.writeText = function (text) { window.__clip = text; return Promise.resolve(); };
      return true;
      """)

      click(session, css("#track-#{track.slug} button[data-cert]"))

      svg =
        run_js(session, "return decodeURIComponent((window.__cert || '').split(',')[1] || '');")

      assert svg =~ "Ada Lovelace"
      assert svg =~ "Certificate of Completion"
      assert svg =~ track.title

      click(session, css("#track-#{track.slug} button[data-copy-badge]"))

      # The button says so for a moment (its source text; the stylesheet lowercases buttons).
      assert run_js(session, """
             return document.querySelector('#track-#{track.slug} button[data-copy-badge]')
               .textContent.trim();
             """) == "✓ Copied markdown"

      assert run_js(session, "return window.__clip;") =~ "/labs/badge/#{track.slug}.svg"
    end
  end
end
