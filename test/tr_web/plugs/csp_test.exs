defmodule TrWeb.Plugs.CSPTest do
  use TrWeb.ConnCase, async: true

  alias TrWeb.Plugs.CSP

  test "call/2 sets a Content-Security-Policy header", %{conn: conn} do
    conn = CSP.call(conn, CSP.init([]))
    assert [csp] = get_resp_header(conn, "content-security-policy")

    assert csp =~ "default-src 'self'"
    assert csp =~ "object-src 'none'"
    assert csp =~ "base-uri 'self'"
    assert csp =~ "frame-ancestors 'self'"
    assert csp =~ "form-action 'self'"
  end

  test "script-src is strict: no unsafe-inline or unsafe-eval" do
    script =
      CSP.header()
      |> String.split(";")
      |> Enum.map(&String.trim/1)
      |> Enum.find(&String.starts_with?(&1, "script-src"))

    refute script =~ "'unsafe-inline'"
    refute script =~ "'unsafe-eval'"
    # wasm-unsafe-eval is required for the v86 in-browser VM and is much narrower
    assert script =~ "'wasm-unsafe-eval'"
  end

  test "style-src allows unsafe-inline for server-rendered inline styles" do
    style =
      CSP.header()
      |> String.split(";")
      |> Enum.map(&String.trim/1)
      |> Enum.find(&String.starts_with?(&1, "style-src"))

    assert style =~ "'unsafe-inline'"
  end

  test "the donation widget's hosts are gone and every other source is unchanged" do
    refute CSP.header() =~ "buymeacoffee"
    refute CSP.header() =~ "https://github.com"

    assert CSP.header() ==
             "default-src 'self'; " <>
               "script-src 'self' 'wasm-unsafe-eval' blob: https://cdn.jsdelivr.net https://static.cloudflareinsights.com; " <>
               "style-src 'self' 'unsafe-inline' https://cdn.jsdelivr.net; " <>
               "img-src 'self' data: https:; " <>
               "font-src 'self' data: https://cdn.jsdelivr.net; " <>
               "connect-src 'self' https://cdn.jsdelivr.net https://cloudflareinsights.com; " <>
               "frame-src 'self' https://www.youtube.com https://www.youtube-nocookie.com; " <>
               "worker-src 'self' blob:; object-src 'none'; base-uri 'self'; " <>
               "frame-ancestors 'self'; form-action 'self'"
  end

  test "the YouTube frame sources stay only while the sponsor video frame exists" do
    assert CSP.header() =~
             "frame-src 'self' https://www.youtube.com https://www.youtube-nocookie.com"

    # Their one consumer: the sponsor-only video on a post flagged `sponsored: true`. If this frame
    # goes, the two sources go with it.
    post_live = File.read!("lib/tr_web/live/post_live.ex")
    assert post_live =~ "<iframe"
    assert post_live =~ "src={decrypt(@post.video)}"

    moduledoc = File.read!("lib/tr_web/plugs/csp.ex")
    assert moduledoc =~ "PostLive.post_body"
    refute moduledoc =~ "videos on sponsored posts"
  end

  test "the header is applied to browser routes", %{conn: conn} do
    conn = get(conn, ~p"/en/about")
    assert [csp] = get_resp_header(conn, "content-security-policy")
    assert csp =~ "default-src 'self'"
  end
end
