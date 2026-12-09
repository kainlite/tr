defmodule TrWeb.Integration.HomeIntegrationTest do
  use TrWeb.FeatureCase, async: false
  use Wallaby.Feature

  import Wallaby.Query

  alias Wallaby.Browser

  @nav "nav.lumen-nav__pill"
  @en_headline "security-first software, understood in depth."
  @es_headline "software con la seguridad primero, entendido en profundidad."

  # The page lowercases its copy with CSS text-transform and Chromium reports
  # the transformed text, so headlines are compared lowercased.
  defp headline(session) do
    session
    |> Browser.text(css("h1"))
    |> String.downcase()
    |> String.replace(~r/\s+/, " ")
  end

  defp run_js(session, script) do
    Browser.execute_script(session, script, fn value -> send(self(), {:script, value}) end)

    receive do
      {:script, value} -> value
    after
      5_000 -> flunk("execute_script returned nothing for: #{script}")
    end
  end

  defp dark?(session) do
    run_js(session, "return document.documentElement.classList.contains('dark')")
  end

  @phone_width 375

  # Headless Chromium will not size a window below roughly 500 px, so the page
  # is loaded in a same-origin iframe of the phone width: its viewport, and
  # therefore its media queries, are genuinely @phone_width wide.
  defp load_phone_frame(session, path) do
    run_js(session, """
    var frame = document.createElement('iframe');
    frame.id = 'phone-frame';
    frame.style.cssText = 'position:fixed;top:0;left:0;width:#{@phone_width}px;height:800px;border:0;z-index:2147483647';
    frame.src = '#{path}';
    document.body.appendChild(frame);
    return true;
    """)

    await_frame_ready(session)
  end

  defp await_frame_ready(session, attempts \\ 100) do
    ready =
      run_js(session, """
      var w = document.getElementById('phone-frame').contentWindow;
      return w.document.readyState === 'complete' &&
        w.document.fonts.status === 'loaded' &&
        w.document.querySelector('.lumen') !== null;
      """)

    cond do
      ready ->
        session

      attempts == 0 ->
        flunk("the phone frame never finished loading")

      true ->
        Process.sleep(100)
        await_frame_ready(session, attempts - 1)
    end
  end

  defp frame_overflow(session) do
    run_js(session, """
    var w = document.getElementById('phone-frame').contentWindow;
    var offenders = [];
    w.document.querySelectorAll('.lumen, .lumen *').forEach(function (el) {
      var r = el.getBoundingClientRect();
      if (r.width === 0 && r.height === 0) return;
      if (r.right > w.innerWidth + 0.5 || r.left < -0.5) {
        offenders.push(el.tagName.toLowerCase() + '.' + (el.getAttribute('class') || '') +
          ' [' + Math.round(r.left) + ', ' + Math.round(r.right) + ']');
      }
    });
    return {width: w.innerWidth, count: w.document.querySelectorAll('.lumen *').length, offenders: offenders};
    """)
  end

  defp await_headline(session, expected, attempts \\ 50) do
    cond do
      headline(session) == expected ->
        session

      attempts == 0 ->
        flunk("expected headline #{inspect(expected)}, got #{inspect(headline(session))}")

      true ->
        Process.sleep(100)
        await_headline(session, expected, attempts - 1)
    end
  end

  defp await_path(session, path, attempts \\ 50) do
    cond do
      Browser.current_path(session) == path ->
        session

      attempts == 0 ->
        flunk("expected path #{path}, got #{Browser.current_path(session)}")

      true ->
        Process.sleep(100)
        await_path(session, path, attempts - 1)
    end
  end

  describe "Company home page" do
    test "shows the English headline", %{session: session} do
      session = visit(session, "/en")

      assert headline(session) == @en_headline
    end

    test "navigates to the blog, back through the nav wordmark, and to Spanish", %{
      session: session
    } do
      session =
        session
        |> visit("/en")
        |> click(css("#{@nav} a[href='/en/blog']"))
        |> await_path("/en/blog")
        |> click(css("#{@nav} a.lumen-nav__brand[href='/en']"))
        |> await_path("/en")
        |> await_headline(@en_headline)
        |> click(css("#{@nav} a[hreflang='es']"))
        |> await_path("/es")
        |> await_headline(@es_headline)

      assert headline(session) == @es_headline
    end

    test "the theme toggle flips the dark class", %{session: session} do
      session = visit(session, "/en")
      before_click = dark?(session)

      session =
        click(
          session,
          xpath("//nav[contains(@class,'lumen-nav__pill')]//button[normalize-space()='Theme']")
        )

      after_click = dark?(session)

      assert before_click != after_click
    end

    test "no element overflows the viewport at 375 px in English and Spanish", %{
      session: session
    } do
      for path <- ["/en", "/es"] do
        session = session |> visit(path) |> load_phone_frame(path)
        result = frame_overflow(session)

        assert result["width"] == @phone_width
        assert result["count"] > 50, "#{path} rendered too few elements to be a real check"

        assert result["offenders"] == [],
               "#{path} has elements outside the #{@phone_width} px viewport: " <>
                 Enum.join(result["offenders"], "; ")
      end
    end
  end
end
